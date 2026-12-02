import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';

/// 빌드 줄 표시용: 앱 버전·빌드 번호, 빌드 종류, 기기·OS
typedef DevBuildLine = ({
  String appVersion,
  String buildKindName,
  String deviceDescription,
});

final devBuildLineProvider = Provider.autoDispose<DevBuildLine>((Ref ref) {
  return (
    appVersion: ref.watch(appVersionProvider).value ?? 'unknown',
    buildKindName: AppBuildFlavor.buildKindName,
    deviceDescription: ref.watch(deviceDescriptionProvider),
  );
});

/// 상태 전체 JSON: 열 때마다 최신 값으로 새로 만듦 (복사·공유용)
final devStateReportJsonProvider = Provider.autoDispose<String>((Ref ref) {
  final List<Shot> shots =
      ref.watch(shotLibraryProvider).value?.shots ?? const <Shot>[];
  final List<AnalysisJob> jobs = ref.watch(analysisQueueProvider);
  final DevBuildLine buildLine = ref.watch(devBuildLineProvider);
  return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'app': buildLine.appVersion,
    'buildKind': buildLine.buildKindName,
    'device': buildLine.deviceDescription,
    'library': <String, Object?>{
      'shotCount': shots.length,
      'indexSchemaVersion': ShotLibraryIndex.currentSchemaVersion,
      'analysisStatusCounts': _countShotAnalysisStatuses(shots),
    },
    'analysisQueue': <String, Object?>{
      'activeJobCount': jobs.where((AnalysisJob job) => job.isActive).length,
      'jobStatusCounts': _countJobStatuses(jobs),
    },
    'activeSimulations': ref.watch(devSimulationProvider).activeNames,
    'recentAnalyses': DiagnosticSummaryLog.recentSummaries(),
  });
});

/// 샷 분석 상태별 개수 (분석 기록 없음은 none)
Map<String, int> _countShotAnalysisStatuses(List<Shot> shots) {
  final Map<String, int> counts = <String, int>{};
  for (final Shot shot in shots) {
    final String statusName = shot.analysis?.status.name ?? 'none';
    counts[statusName] = (counts[statusName] ?? 0) + 1;
  }
  return counts;
}

Map<String, int> _countJobStatuses(List<AnalysisJob> jobs) {
  final Map<String, int> counts = <String, int>{};
  for (final AnalysisJob job in jobs) {
    counts[job.status.name] = (counts[job.status.name] ?? 0) + 1;
  }
  return counts;
}

/// 마지막 분석 판단값 요약 (없으면 null)
String? readLastAnalysisSummary() {
  final List<String> summaries = DiagnosticSummaryLog.recentSummaries(
    maximumCount: 1,
  );
  return summaries.isEmpty ? null : summaries.first;
}
