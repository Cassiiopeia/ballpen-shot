import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_session.dart';

/// 지금 시각 공급 (시험은 고정 시각)
final analysisPromptClockProvider = Provider<DateTime Function()>(
  (Ref ref) => DateTime.now,
);

/// 알림 권한 시트 상태 2개: idle 띄울 것 없음, requested 띄울 차례 (홈 화면이 띄우고 markShown)
enum AnalysisNotificationPromptState { idle, requested }

final analysisNotificationPromptProvider =
    NotifierProvider<
      AnalysisNotificationPromptNotifier,
      AnalysisNotificationPromptState
    >(AnalysisNotificationPromptNotifier.new);

/// 긴 분석 판정: 진행 중 2개 이상(여러 샷) 또는 남은 예상 30초 이상
abstract final class AnalysisDurationPolicy {
  // 알림을 물어볼 만큼 긴 분석의 남은 예상 시간 (초)
  static const int longAnalysisSeconds = 30;
  // 예상에 쓸 최소 진행률 (초반 값은 흔들려 쓰지 않음)
  static const double minimumProgressForEstimate = 0.1;

  /// 진행 중 작업 > 긴 분석인지 (분석 중 영상의 지금까지 속도로 남은 영상까지 예상)
  static bool isLongAnalysis(
    List<AnalysisJob> jobs, {
    required Duration analyzingElapsed,
  }) {
    final List<AnalysisJob> activeJobs = <AnalysisJob>[
      for (final AnalysisJob job in jobs)
        if (job.isActive) job,
    ];
    if (activeJobs.length >= 2) return true;
    final AnalysisJob? analyzingJob = activeJobs
        .where((AnalysisJob job) => job.status == AnalysisJobStatus.analyzing)
        .firstOrNull;
    if (analyzingJob == null ||
        analyzingJob.progress.fraction < minimumProgressForEstimate) {
      return false;
    }
    final double fraction = analyzingJob.progress.fraction;
    final double secondsPerJob =
        analyzingElapsed.inMilliseconds / 1000 / fraction;
    return secondsPerJob * (1 - fraction) >= longAnalysisSeconds;
  }
}

/// 알림 권한 시트 (#152, #153 공통 권한 시트): 긴 분석을 처음 시작할 때 한 번
/// 아직 묻지 않은 권한이고 시트에 답한 적 없을 때만, [알림 받기]에서만 OS 요청, 답하면 다시 묻지 않음
class AnalysisNotificationPromptNotifier
    extends Notifier<AnalysisNotificationPromptState> {
  static const String _logTag = 'notification prompt';
  // preferences.json: 알림 시트에 답했는지 (true 답함, 알림 받기·나중에 공통)
  static const String hasAnsweredPreferenceKey =
      'hasAnsweredAnalysisNotificationPrompt';

  bool _hasCheckedThisRun = false;
  int? _analyzingJobId;
  DateTime? _analyzingStartedAt;

  @override
  AnalysisNotificationPromptState build() {
    if (ref.read(isAnalysisContinuationSupportedProvider)) {
      ref.listen<List<AnalysisJob>>(
        analysisQueueProvider,
        (_, List<AnalysisJob> jobs) => _onQueueChanged(jobs),
      );
    }
    return AnalysisNotificationPromptState.idle;
  }

  /// 시트를 띄웠음 (이번 실행에서는 다시 띄우지 않음)
  void markShown() => state = AnalysisNotificationPromptState.idle;

  /// [알림 받기]: 답 기록 > OS 요청 > 허용이면 앱 밖 이어 가기 다시 시도
  Future<void> accept() async {
    await _recordAnswered();
    final AppPermissionStatus status = await ref
        .read(notificationAccessProvider)
        .request();
    AppLogger.info(_logTag, 'accepted : status=${status.name}');
    ref.invalidate(notificationAccessStatusProvider);
    if (status.isGranted) {
      ref.read(analysisContinuationSessionProvider).retryStart();
    }
  }

  /// [나중에]: 답 기록만 (설정의 권한 묶음에서 다시 켬)
  Future<void> decline() async {
    AppLogger.info(_logTag, 'declined');
    await _recordAnswered();
  }

  Future<void> _recordAnswered() => ref
      .read(appPreferenceStoreProvider)
      .writeBool(hasAnsweredPreferenceKey, isEnabled: true);

  /// 대기열 변화: 분석 중 영상의 시작 시각 기록 > 긴 분석이면 한 번만 조건 확인
  void _onQueueChanged(List<AnalysisJob> jobs) {
    if (_hasCheckedThisRun) return;
    final AnalysisJob? analyzingJob = jobs
        .where((AnalysisJob job) => job.status == AnalysisJobStatus.analyzing)
        .firstOrNull;
    final DateTime now = ref.read(analysisPromptClockProvider)();
    if (analyzingJob?.id != _analyzingJobId) {
      _analyzingJobId = analyzingJob?.id;
      _analyzingStartedAt = now;
    }
    final Duration analyzingElapsed = now.difference(
      _analyzingStartedAt ?? now,
    );
    if (!AnalysisDurationPolicy.isLongAnalysis(
      jobs,
      analyzingElapsed: analyzingElapsed,
    )) {
      return;
    }
    _hasCheckedThisRun = true;
    unawaited(_showIfNotAsked());
  }

  /// 묻지 않은 권한이고 답한 적 없으면 시트 표시
  Future<void> _showIfNotAsked() async {
    final bool hasAnswered =
        await ref
            .read(appPreferenceStoreProvider)
            .readBool(hasAnsweredPreferenceKey) ??
        false;
    if (hasAnswered || !ref.mounted) return;
    final AppPermissionStatus status = await ref
        .read(notificationAccessProvider)
        .readStatus();
    if (status != AppPermissionStatus.notRequested || !ref.mounted) return;
    AppLogger.info(_logTag, 'shown');
    state = AnalysisNotificationPromptState.requested;
  }
}
