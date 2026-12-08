import 'dart:async';

import 'package:ballpen_shot/core/lifecycle/app_foreground_state.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/home/application/analyzing_shot_marker.dart';
import 'package:flutter_riverpod/misc.dart';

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
    Duration? pickedImpactTime,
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

  void fail(int analyzeIndex, Object error) =>
      _pendingResults[analyzeIndex].completeError(error);
}

/// 가짜 분석 공통 교체: 서비스·영상 소스·분석 중 표식 저장소 (표식은 앱 재시작 시험이 넘긴 저장소, 없으면 새 메모리)
/// 앞 화면 여부는 readIsAppInForeground (없으면 항상 앞)
List<Override> createQueueOverrides(
  QueueFakeAutoTrackService service, {
  AppPreferenceStore? markerStore,
  bool Function()? readIsAppInForeground,
}) => <Override>[
  isAutoTrackSupportedProvider.overrideWithValue(true),
  isAppInForegroundProvider.overrideWithValue(
    readIsAppInForeground ?? () => true,
  ),
  analyzingShotMarkerStoreProvider.overrideWithValue(
    markerStore ?? MemoryAppPreferenceStore(),
  ),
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
