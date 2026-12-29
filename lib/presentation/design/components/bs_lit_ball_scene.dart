import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:ballpen_shot/core/audio/audio_session_releaser.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 빛이 훑는 공 장면 (새 버전 안내, 코드로 PRO 가 열린 순간): 첫 장면 그림 > 영상 한 번 재생 > 마지막 장면에서 멈춤
/// 동작 줄이기·재생 실패는 마지막 장면 그림 한 장, 다른 앱의 소리는 멈추지 않음
class BsLitBallScene extends StatefulWidget {
  const BsLitBallScene({super.key, required this.description});

  // 화면을 읽어 주는 기능용 설명
  final String description;

  @override
  State<BsLitBallScene> createState() => _BsLitBallSceneState();
}

class _BsLitBallSceneState extends State<BsLitBallScene> {
  static const String _logTag = 'ball scene';

  VideoPlayerController? _video;
  bool _hasFailed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 동작 줄이기 값은 첫 화면보다 늦게 올 수 있어 켜지면 재생기를 버림
    if (BsMotion.isReduced(context)) {
      _releaseVideo();
    } else if (_video == null && !_hasFailed) {
      unawaited(_play());
    }
  }

  @override
  void dispose() {
    _releaseVideo();
    super.dispose();
  }

  Future<void> _play() async {
    final VideoPlayerController video = VideoPlayerController.asset(
      BsIllustrationKind.updateBallVideoPath,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _video = video;
    try {
      await video.initialize();
      if (!mounted || _video != video) return;
      setState(() {});
      await video.play();
    } catch (error) {
      AppLogger.warning(_logTag, 'scene video failed', error: error);
      _releaseVideo();
      if (mounted) setState(() => _hasFailed = true);
    }
  }

  /// 재생기 해제 > 섞어 재생 설정 되돌림 (오디오 설정이 앱 전체에 남아 편집 화면 영상에 번지지 않게)
  /// 세션을 먼저 끔: 켜진 채 되돌리면 다른 앱의 음악이 끊김, 못 끄면 되돌리지 않음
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
      child: Center(
        child: AspectRatio(
          aspectRatio: _aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // 영상이 뜨기 전에도 빈 화면이 없게 아래에 깔아 둠
              BsIllustration.fill(
                kind: isStill
                    ? BsIllustrationKind.updateBallLast
                    : BsIllustrationKind.updateBallFirst,
              ),
              if (!isStill && video != null && video.value.isInitialized)
                VideoPlayer(video),
            ],
          ),
        ),
      ),
    );
  }

  // 렌더 750x1000
  static const double _aspectRatio = 3 / 4;
}
