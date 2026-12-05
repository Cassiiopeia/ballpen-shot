import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'fake_editor_playback.dart';

/// 영상 fps > 4초 영상의 전체 프레임 수, 1초 위치 프레임 번호, 1프레임 이동 후 시각, 표시 fps (#195)
Future<void> _expectFrameUnits({
  required double videoFramesPerSecond,
  required int totalFrameCount,
  required int frameIndexAtOneSecond,
  required Duration afterOneStep,
  required int displayFramesPerSecond,
}) async {
  final FakeEditorPlayback playback = FakeEditorPlayback(
    videoFramesPerSecond: videoFramesPerSecond,
  );
  expect(playback.totalFrameCount, totalFrameCount);
  expect(
    playback.toFrameIndex(const Duration(seconds: 1)),
    frameIndexAtOneSecond,
  );
  expect(playback.displayFramesPerSecond, displayFramesPerSecond);
  await playback.stepFrames(1);
  expect(playback.position.value, afterOneStep);
  // 프레임 번호로 이동하면 같은 번호로 돌아옴
  await playback.seekToFrame(frameIndexAtOneSecond);
  expect(playback.toFrameIndex(playback.position.value), frameIndexAtOneSecond);
}

void main() {
  testRows('편집기 프레임 단위: 영상 fps 기준', <String, Future<void> Function()>{
    '30fps': () => _expectFrameUnits(
      videoFramesPerSecond: 30,
      totalFrameCount: 120,
      frameIndexAtOneSecond: 30,
      afterOneStep: const Duration(microseconds: 33333),
      displayFramesPerSecond: 30,
    ),
    '60fps': () => _expectFrameUnits(
      videoFramesPerSecond: 60,
      totalFrameCount: 240,
      frameIndexAtOneSecond: 60,
      afterOneStep: const Duration(microseconds: 16667),
      displayFramesPerSecond: 60,
    ),
    '29.97fps 는 30fps 로 표시': () => _expectFrameUnits(
      videoFramesPerSecond: 29.97,
      totalFrameCount: 120,
      frameIndexAtOneSecond: 30,
      afterOneStep: const Duration(microseconds: 33367),
      displayFramesPerSecond: 30,
    ),
    '240fps 슬로모션': () => _expectFrameUnits(
      videoFramesPerSecond: 240,
      totalFrameCount: 960,
      frameIndexAtOneSecond: 240,
      afterOneStep: const Duration(microseconds: 4167),
      displayFramesPerSecond: 240,
    ),
  });
}
