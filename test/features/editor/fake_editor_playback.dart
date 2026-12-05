import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:flutter/foundation.dart';

/// 영상 없이 쓰는 재생 조작: 탐색은 시각만 바꾸고 호출을 기록
class FakeEditorPlayback extends EditorPlayback {
  FakeEditorPlayback({
    this.videoDuration = const Duration(seconds: 4),
    this.videoFramesPerSecond = EditorPlayback.fallbackFramesPerSecond,
  });

  final ValueNotifier<Duration> positionNotifier = ValueNotifier<Duration>(
    Duration.zero,
  );
  final ValueNotifier<bool> isPlayingNotifier = ValueNotifier<bool>(false);

  @override
  final Duration videoDuration;

  @override
  final double videoFramesPerSecond;

  @override
  ValueListenable<Duration> get position => positionNotifier;

  @override
  ValueListenable<bool> get isPlaying => isPlayingNotifier;

  @override
  Future<void> togglePlayback() async {
    isPlayingNotifier.value = !isPlayingNotifier.value;
  }

  @override
  Future<void> seekTo(Duration target) async {
    isPlayingNotifier.value = false;
    positionNotifier.value = target < Duration.zero
        ? Duration.zero
        : (target > videoDuration ? videoDuration : target);
  }
}
