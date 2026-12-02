import 'dart:async';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:flutter_riverpod/misc.dart';

import '../auto_track/auto_track_test_factory.dart';
import '../auto_track/synthetic_swing_source.dart';

/// 분석 요청을 받은 순서대로 쌓아 두고, 시험이 영상별로 끝내거나 실패시키는 가짜 서비스
/// 취소하면 실제 서비스처럼 대기 중인 읽기가 바로 풀림
class QueueFakeAutoTrackService extends AutoTrackService {
  QueueFakeAutoTrackService();

  final List<AutoTrackRun> runs = <AutoTrackRun>[];
  final List<Completer<AutoTrackResult>> _pendingResults =
      <Completer<AutoTrackResult>>[];
  // 동시에 진행 중이던 분석 수의 최대값 (하나씩이면 1)
  int maximumConcurrentCount = 0;
  int _concurrentCount = 0;

  int get analyzeCallCount => runs.length;

  @override
  Future<AutoTrackResult> analyze({
    required SwingFrameSource frameSource,
    required SwingAudioSource audioSource,
    required AutoTrackRun run,
    String videoFileName = 'unknown',
  }) async {
    final Completer<AutoTrackResult> pendingResult =
        Completer<AutoTrackResult>();
    runs.add(run);
    _pendingResults.add(pendingResult);
    _concurrentCount++;
    if (_concurrentCount > maximumConcurrentCount) {
      maximumConcurrentCount = _concurrentCount;
    }
    try {
      return await run.guard(pendingResult.future, const Duration(hours: 1));
    } finally {
      _concurrentCount--;
    }
  }

  void report(int analyzeIndex, AutoTrackStage stage, double progress) =>
      runs[analyzeIndex].report(stage, progress);

  void complete(int analyzeIndex, AutoTrackResult result) =>
      _pendingResults[analyzeIndex].complete(result);

  /// 남은 분석을 모두 끝내 대기 타이머를 정리 (위젯 시험이 끝날 때)
  Future<void> drain(Future<void> Function() pumpFrame) async {
    int drainedCount = 0;
    while (drainedCount < _pendingResults.length) {
      final Completer<AutoTrackResult> pendingResult =
          _pendingResults[drainedCount++];
      if (!pendingResult.isCompleted) {
        pendingResult.complete(createTestResult());
      }
      await pumpFrame();
      await pumpFrame();
    }
  }

  void fail(int analyzeIndex, Object error) =>
      _pendingResults[analyzeIndex].completeError(error);
}

List<Override> createQueueOverrides(
  QueueFakeAutoTrackService service, {
  bool isSupported = true,
}) => <Override>[
  isAutoTrackSupportedProvider.overrideWithValue(isSupported),
  autoTrackServiceProvider.overrideWithValue(service),
  swingSourcesFactoryProvider.overrideWithValue((String videoPath) {
    final SyntheticSwingSource source = SyntheticSwingSource(
      const SyntheticSwingScene(),
    );
    return (
      frameSource: source as SwingFrameSource,
      audioSource: source as SwingAudioSource,
    );
  }),
];
