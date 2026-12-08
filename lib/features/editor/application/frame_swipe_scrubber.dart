import 'package:ballpen_shot/features/editor/application/editor_playback.dart';

/// 영상 좌우 밀기 > 프레임 넘기기: 시작 프레임에서 민 거리만큼 앞(오른쪽)·뒤(왼쪽)
class FrameSwipeScrubber {
  FrameSwipeScrubber({required this.playback, required this.pixelsPerFrame});

  final EditorPlayback playback;
  // 프레임 한 장을 넘기는 화면 거리
  final double pixelsPerFrame;

  int _startFrame = 0;
  int _targetFrame = 0;
  double _distancePixels = 0;

  /// 재생 중이면 멈추고 지금 프레임을 기준으로
  void start() {
    if (playback.isPlaying.value) playback.togglePlayback();
    _startFrame = playback.toFrameIndex(playback.position.value);
    _targetFrame = _startFrame;
    _distancePixels = 0;
  }

  /// 가로 이동분 누적 > 프레임이 바뀔 때만 이동
  void dragBy(double deltaPixels) {
    _distancePixels += deltaPixels;
    final int nextFrame =
        (_startFrame + (_distancePixels / pixelsPerFrame).truncate()).clamp(
          0,
          playback.totalFrameCount,
        );
    if (nextFrame == _targetFrame) return;
    _targetFrame = nextFrame;
    playback.seekToFrame(nextFrame);
  }
}
