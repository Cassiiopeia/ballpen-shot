import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:ballpen_shot/core/audio/audio_session_releaser.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 첫 실행의 티샷 장면: 첫 장면 그림 > 영상 한 번 재생 > 마지막 장면에서 멈춤
/// 영상 위 그림(선)은 overlayBuilder 가 재생 시각에 맞춰 영상과 같은 칸에 그림
/// 동작 줄이기·재생 실패는 마지막 장면 한 장, 다른 앱의 소리는 멈추지 않음
class BsDriveScene extends StatefulWidget {
  const BsDriveScene({
    super.key,
    required this.description,
    required this.liftFraction,
    required this.overlayBuilder,
    required this.onFinished,
  });

  // 영상 길이 (tool/intro_drive_scene.py 와 같은 값)
  static const Duration length = Duration(milliseconds: 5200);

  // 화면을 읽어 주는 기능용 설명
  final String description;
  // 장면을 위로 올리는 정도 (영상 높이 비율)
  final double liftFraction;
  final Widget Function(BuildContext context, Duration position) overlayBuilder;
  // 끝 장면에 닿으면 한 번
  final VoidCallback onFinished;

  @override
  State<BsDriveScene> createState() => _BsDriveSceneState();
}

class _BsDriveSceneState extends State<BsDriveScene>
    with SingleTickerProviderStateMixin {
  static const String _logTag = 'drive scene';
  // 영상 크기 1080x2340
  static const Size _videoSize = Size(1080, 2340);

  final ValueNotifier<Duration> _position = ValueNotifier<Duration>(
    Duration.zero,
  );
  // 재생기가 알려 준 시각 사이를 화면 주기로 메움
  late final Ticker _ticker = createTicker(_onTick);
  final Stopwatch _sinceReported = Stopwatch();
  Duration _reported = Duration.zero;
  VideoPlayerController? _video;
  bool _isReadingPosition = false;
  bool _isFinished = false;
  bool _hasFailed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 동작 줄이기 값은 첫 화면보다 늦게 올 수 있어 켜지면 재생기를 버림 (#751)
    if (BsMotion.isReduced(context)) {
      _releaseVideo();
      _finish();
    } else if (_video == null && !_hasFailed && !_isFinished) {
      unawaited(_play());
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _releaseVideo();
    _position.dispose();
    super.dispose();
  }

  /// 영상 준비 > 첫 화면이 그려진 뒤 재생 (설치 직후 멈춤 방지, #697)
  Future<void> _play() async {
    final VideoPlayerController video = VideoPlayerController.asset(
      BsIllustrationKind.introDriveVideoPath,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = video;
    try {
      await video.initialize();
      await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
      if (!mounted || _video != video) return;
      setState(() {});
      await video.play();
      if (mounted && _video == video) _ticker.start();
    } catch (error) {
      AppLogger.warning(_logTag, 'scene video failed', error: error);
      _releaseVideo();
      if (!mounted) return;
      setState(() => _hasFailed = true);
      _finish();
    }
  }

  void _onTick(Duration elapsed) {
    final VideoPlayerController? video = _video;
    if (video == null) return;
    if (!_isReadingPosition) unawaited(_readPosition(video));
    final Duration estimate = video.value.isPlaying
        ? _reported + _sinceReported.elapsed
        : _reported;
    if (video.value.isCompleted || estimate >= BsDriveScene.length) {
      _finish();
    } else if (estimate > _position.value) {
      _position.value = estimate;
    }
  }

  Future<void> _readPosition(VideoPlayerController video) async {
    _isReadingPosition = true;
    try {
      final Duration? position = await video.position;
      if (position != null && position != _reported) {
        _reported = position;
        _sinceReported
          ..reset()
          ..start();
      }
    } catch (error) {
      AppLogger.warning(_logTag, 'position read failed', error: error);
    } finally {
      _isReadingPosition = false;
    }
  }

  // 빌드 중에도 불려 알림은 다음 프레임으로
  void _finish() {
    if (_isFinished) return;
    _isFinished = true;
    if (_ticker.isActive) _ticker.stop();
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) return;
      _position.value = BsDriveScene.length;
      widget.onFinished();
    });
  }

  /// 재생기 해제 > 섞어 재생 설정 되돌림 (세션을 먼저 끔: 다른 앱의 음악이 끊기지 않게)
  void _releaseVideo() {
    final VideoPlayerController? video = _video;
    if (video == null) return;
    _video = null;
    unawaited(_disposeAndRestoreAudio(video));
  }

  Future<void> _disposeAndRestoreAudio(VideoPlayerController video) async {
    try {
      await video.dispose();
      if (!await const AudioSessionReleaser().release()) return;
      await VideoPlayerPlatform.instance.setMixWithOthers(false);
    } catch (error) {
      AppLogger.warning(_logTag, 'scene video release failed', error: error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? video = _video;
    final bool isStill = _hasFailed || BsMotion.isReduced(context);
    return Semantics(
      label: widget.description,
      image: true,
      child: ColoredBox(
        color: BsColors.renderStage,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // 칸을 덮는 크기, 가로 가운데 · 위 기준
            final double scale =
                constraints.maxWidth / _videoSize.width >
                    constraints.maxHeight / _videoSize.height
                ? constraints.maxWidth / _videoSize.width
                : constraints.maxHeight / _videoSize.height;
            final Size shown = _videoSize * scale;
            return ClipRect(
              child: Stack(
                children: <Widget>[
                  Positioned(
                    left: (constraints.maxWidth - shown.width) / 2,
                    top: -shown.height * widget.liftFraction,
                    width: shown.width,
                    height: shown.height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        // 영상이 뜨기 전에도 빈 화면이 없게 아래에 깔아 둠
                        BsIllustration.fill(
                          kind: isStill
                              ? BsIllustrationKind.introDriveLast
                              : BsIllustrationKind.introDriveFirst,
                        ),
                        if (!isStill &&
                            video != null &&
                            video.value.isInitialized)
                          VideoPlayer(video),
                        RepaintBoundary(
                          child: ValueListenableBuilder<Duration>(
                            valueListenable: _position,
                            builder:
                                (
                                  BuildContext context,
                                  Duration position,
                                  Widget? child,
                                ) => widget.overlayBuilder(context, position),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
