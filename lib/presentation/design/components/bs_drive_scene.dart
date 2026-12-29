import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:ballpen_shot/core/audio/audio_session_releaser.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 첫 실행의 티샷 장면: 첫 장면 그림 > 영상 한 번 재생 > 마지막 장면에서 멈춤
/// 영상 위 그림(선)은 overlayBuilder 가 재생 시각에 맞춰 영상과 같은 칸에 그림
/// 동작 줄이기·재생 실패·멈춤은 마지막 장면 한 장, 다른 앱의 소리는 멈추지 않음
class BsDriveScene extends StatefulWidget {
  const BsDriveScene({
    super.key,
    required this.description,
    required this.liftFraction,
    required this.overlayBuilder,
    required this.overlayEndHeight,
    required this.onFinished,
  });

  // 영상 길이 (tool/intro_drive_scene.py 와 같은 값)
  static const Duration length = Duration(milliseconds: 5200);

  // 화면을 읽어 주는 기능용 설명
  final String description;
  // 장면을 위로 올리는 정도 (영상 높이 비율)
  final double liftFraction;
  final Widget Function(BuildContext context, Duration position) overlayBuilder;
  // 위 그림이 사라지는 높이 (장면 위 기준, 아래 글과 겹치지 않게)
  final double overlayEndHeight;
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
  // 글이 높아 선이 거의 가려지면 장면을 더 올림: 선이 남아야 할 아래 끝과 올림 상한 (영상 높이 비율)
  static const double _visibleLineBottom = 0.5;
  static const double _maximumAutomaticLift = 0.18;
  // 준비가 끝나길 기다리는 한도, 재생 위치가 멈춰 있어도 되는 한도
  static const Duration _startLimit = Duration(seconds: 3);
  static const Duration _stallLimit = Duration(seconds: 2);
  // 알려 준 시각보다 앞서 채우는 한도, 한 프레임으로 셀 시간 한도 (앱을 나갔던 시간 제외)
  static const Duration _estimateLimit = Duration(milliseconds: 100);

  final ValueNotifier<Duration> _position = ValueNotifier<Duration>(
    Duration.zero,
  );
  // 재생기가 알려 준 시각 사이를 화면 주기로 메움
  late final Ticker _ticker;
  final Stopwatch _sinceReported = Stopwatch();
  Duration _reported = Duration.zero;
  Duration _stalled = Duration.zero;
  Duration _lastTick = Duration.zero;
  VideoPlayerController? _video;
  bool _isReadingPosition = false;
  bool _isFinished = false;
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    // 시작 전에 닫혀도 dispose 에서 새로 만들지 않게 미리 생성
    _ticker = createTicker(_onTick);
  }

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

  /// 영상 준비 > 첫 화면이 그려진 뒤 재생 (설치 직후 멈춤 방지, #697), 한도를 넘기면 끝 장면
  Future<void> _play() async {
    final VideoPlayerController video = VideoPlayerController.asset(
      BsIllustrationKind.introDriveVideoPath,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = video;
    try {
      await _prepare(video).timeout(_startLimit);
      if (!mounted || _video != video) return;
      setState(() {});
      await video.play().timeout(_startLimit);
      if (mounted && _video == video) _ticker.start();
    } catch (error) {
      if (_video == video) _showLastScene('scene video failed', error);
    }
  }

  Future<void> _prepare(VideoPlayerController video) async {
    await video.initialize();
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  }

  /// 재생을 포기하고 끝 장면과 완성된 선으로
  void _showLastScene(String reason, [Object? error]) {
    AppLogger.warning(_logTag, reason, error: error);
    _releaseVideo();
    if (!mounted) return;
    setState(() => _hasFailed = true);
    _finish();
  }

  void _onTick(Duration elapsed) {
    final VideoPlayerController? video = _video;
    if (video == null) return;
    if (_isStalled(elapsed) || video.value.hasError) {
      _showLastScene('scene video stalled at ${_reported.inMilliseconds}ms');
      return;
    }
    if (!_isReadingPosition) unawaited(_readPosition(video));
    final Duration since = _sinceReported.elapsed;
    final Duration estimate = video.value.isPlaying
        ? _reported + (since < _estimateLimit ? since : _estimateLimit)
        : _reported;
    if (video.value.isCompleted || estimate >= BsDriveScene.length) {
      _finish();
    } else if (estimate > _position.value) {
      _position.value = estimate;
    }
  }

  // 앱이 앞에 있는 동안만 셈
  bool _isStalled(Duration elapsed) {
    final Duration step = elapsed - _lastTick;
    _lastTick = elapsed;
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return false;
    _stalled += step < _estimateLimit ? step : _estimateLimit;
    return _stalled >= _stallLimit;
  }

  Future<void> _readPosition(VideoPlayerController video) async {
    _isReadingPosition = true;
    try {
      final Duration? position = await video.position;
      if (position != null && position != _reported) {
        _reported = position;
        _stalled = Duration.zero;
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

  /// 영상과 같은 칸의 그림, 끝 높이 위에서 옅어져 사라짐
  Widget _buildOverlay(Size shown, double lift) {
    final double end = (widget.overlayEndHeight / shown.height + lift).clamp(
      0,
      1,
    );
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (Rect bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const <Color>[BsColors.textPrimary, BsColors.transparent],
        stops: <double>[
          (end - BsSizes.introLineFadeHeight / shown.height).clamp(0, 1),
          end,
        ],
      ).createShader(bounds),
      child: RepaintBoundary(
        child: ValueListenableBuilder<Duration>(
          valueListenable: _position,
          builder: (BuildContext context, Duration position, Widget? child) =>
              widget.overlayBuilder(context, position),
        ),
      ),
    );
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
            final double lift = math.max(
              widget.liftFraction,
              math.min(
                _maximumAutomaticLift,
                _visibleLineBottom - widget.overlayEndHeight / shown.height,
              ),
            );
            return ClipRect(
              child: Stack(
                children: <Widget>[
                  Positioned(
                    left: (constraints.maxWidth - shown.width) / 2,
                    top: -shown.height * lift,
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
                        _buildOverlay(shown, lift),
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
