import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/analysis_limit/application/reserved_new_video_count_provider.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';

/// 남은 새 영상 분석 수 (제한 없으면 null): 분석을 시작한·시작을 기다리는·가져오는 중인 새 영상을 뺀 값
final remainingAnalysisCountProvider = Provider<int?>((Ref ref) {
  ref.watch(dailyAnalysisCountProvider);
  final int? remaining = ref
      .watch(featureAccessProvider)
      .toRemainingAnalyses(
        ref.read(dailyAnalysisCountProvider.notifier).readTodayCount(),
      );
  if (remaining == null) return null;
  final ShotLibraryState? library = ref.watch(shotLibraryProvider).value;
  // 대기 중인 새 영상은 시작 전에도 자리를 차지 (시작 전에 취소하면 풀림)
  final int pendingNewVideoCount = ref.watch(analysisQueueProvider).where((
    AnalysisJob job,
  ) {
    final String? shotId = job.shotId;
    return job.isActive &&
        shotId != null &&
        (library?.findShot(shotId)?.isDailyAnalysisUncounted ?? false);
  }).length;
  final int importingVideoCount = ref.watch(reservedNewVideoCountProvider);
  return math.max(remaining - pendingNewVideoCount - importingVideoCount, 0);
});
