import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/format/analysis_resume_hint.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 앱 밖 이어 가기 방식 3개 (#152)
/// continued: 앱 밖에서도 끝까지 (Android 포그라운드 서비스, iOS 26 이상 BGContinuedProcessingTask)
/// limited: 시스템이 허락한 시간까지 (iOS 16~25 beginBackgroundTask)
/// unavailable: 앱 안에서만 (알림 권한 없음, 저전력 모드, 시작 실패, 서비스 없는 Android Play 빌드)
enum AnalysisContinuationMode {
  continued,
  limited,
  unavailable;

  bool get isRunning => this != AnalysisContinuationMode.unavailable;
}

/// 이어 가기 시작 결과: 방식 + 못 이어 가는 사유 (#281, 이어 가거나 사유를 주지 않는 플랫폼이면 null)
/// Android 사유: serviceNotDeclared, notificationNotGranted, powerSaveMode, startRejected:{예외 이름}, 채널 실패 channelFailed
typedef AnalysisContinuationStartResult = ({
  AnalysisContinuationMode mode,
  String? unavailableReason,
});

/// 네이티브가 보내는 사건 2개
/// cancelRequested: 진행 알림의 취소 버튼, continuationEnded: 시스템이 이어 가기를 끝냄(시간 만료, 시스템 진행 화면에서 중단)
enum AnalysisContinuationEvent { cancelRequested, continuationEnded }

/// 네이티브 사건 + 사유 (#281): continuationEnded 의 Android 사유 startForegroundFailed:{예외 이름}·timeout, 없으면 null
typedef AnalysisContinuationNativeEvent = ({
  AnalysisContinuationEvent type,
  String? reason,
});

/// 지금 묶음의 앱 밖 진행: 몇 번째/전체, 전체 진행률(%), 끝난·실패 수
/// 같은 %면 같은 값이라 알림 갱신이 % 단위로만 일어남
@immutable
class AnalysisContinuationProgress {
  const AnalysisContinuationProgress({
    required this.currentNumber,
    required this.totalCount,
    required this.percent,
    required this.finishedCount,
    required this.failedCount,
    required this.hasActiveJob,
    this.isPaused = false,
    this.memoryStoppedCount = 0,
  });

  /// 대기열 > 지금 묶음 진행 (분석 중인 영상의 진행률을 전체에 반영)
  factory AnalysisContinuationProgress.fromJobs(
    List<AnalysisJob> jobs, {
    bool isPaused = false,
  }) {
    final AnalysisQueueSummary summary = AnalysisQueueSummary.fromJobs(jobs);
    final int totalCount = summary.totalCount;
    final int endedCount = summary.endedCount;
    return AnalysisContinuationProgress(
      currentNumber: endedCount < totalCount ? endedCount + 1 : totalCount,
      totalCount: totalCount,
      percent: (summary.overallFraction * 100).floor(),
      finishedCount: summary.batchJobs
          .where((AnalysisJob job) => job.status == AnalysisJobStatus.finished)
          .length,
      failedCount: summary.failedCount,
      hasActiveJob: summary.hasActiveJob,
      isPaused: isPaused && summary.hasActiveJob,
      memoryStoppedCount: summary.batchJobs
          .where(
            (AnalysisJob job) =>
                job.status == AnalysisJobStatus.failed &&
                job.failureReason == FailureReason.lowMemory,
          )
          .length,
    );
  }

  final int currentNumber;
  final int totalCount;
  // 0..100
  final int percent;
  final int finishedCount;
  final int failedCount;
  final bool hasActiveJob;
  // 메모리를 기다리며 분석이 멈춰 있는지
  final bool isPaused;
  // 메모리 부족으로 멈춘 영상 수 (실패 수에 포함)
  final int memoryStoppedCount;

  bool get hasEndedJob => finishedCount + failedCount > 0;

  @override
  bool operator ==(Object other) =>
      other is AnalysisContinuationProgress &&
      other.currentNumber == currentNumber &&
      other.totalCount == totalCount &&
      other.percent == percent &&
      other.finishedCount == finishedCount &&
      other.failedCount == failedCount &&
      other.hasActiveJob == hasActiveJob &&
      other.isPaused == isPaused &&
      other.memoryStoppedCount == memoryStoppedCount;

  @override
  int get hashCode => Object.hash(
    currentNumber,
    totalCount,
    percent,
    finishedCount,
    failedCount,
    hasActiveJob,
    isPaused,
    memoryStoppedCount,
  );
}

/// 앱 밖 진행 알림·완료 알림 문구 (네이티브 알림·시스템 진행 화면에 그대로 표시)
abstract final class AnalysisContinuationTexts {
  // 진행 알림의 취소 버튼 (Android)
  static String toCancelAction(AppLocalizations texts) => texts.commonCancel;

  /// 진행 제목: "분석 중 2/5", 메모리를 기다리면 "잠시 멈춤 2/5"
  static String toProgressTitle(
    AppLocalizations texts,
    AnalysisContinuationProgress progress,
  ) =>
      '${progress.isPaused ? texts.analysisStatusPaused : texts.analysisStatusAnalyzing}'
      ' ${progress.currentNumber}/${progress.totalCount}';

  /// 진행 한 줄: "57%", 멈춤이면 뒤에 다음 행동 (AnalysisResumeHint)
  static String toProgressDetail(
    AppLocalizations texts,
    AnalysisContinuationProgress progress,
  ) => progress.isPaused
      ? '${progress.percent}% · ${AnalysisResumeHint.toLine(texts)}'
      : '${progress.percent}%';

  // 시스템이 이어 가기를 끝냈을 때 진행 화면 한 줄
  static String toResumeOnOpenDetail(AppLocalizations texts) =>
      texts.notificationResumeOnOpen;

  /// 시스템이 이어 가기를 끝냈을 때 제목: "잠시 멈춤 2/5"
  static String toPausedTitle(
    AppLocalizations texts,
    AnalysisContinuationProgress progress,
  ) =>
      '${texts.analysisStatusPaused}'
      ' ${progress.currentNumber}/${progress.totalCount}';

  /// 완료 제목: 메모리로 멈춘 영상이 있으면 그 사유, 끝난 샷이 있으면 "분석 완료 3개", 모두 실패면 "분석 실패 2개"
  static String toCompletionTitle(
    AppLocalizations texts,
    AnalysisContinuationProgress progress,
  ) => progress.memoryStoppedCount > 0
      ? texts.analysisStatusFailureMemory
      : progress.finishedCount > 0
      ? texts.notificationAnalysisDone(progress.finishedCount)
      : texts.notificationAnalysisFailed(progress.failedCount);

  /// 완료 한 줄: 메모리 멈춤이면 "앱에서 다시 분석해 주세요", 끝난 샷과 실패가 섞이면 "실패 1개", 아니면 없음
  static String? toCompletionDetail(
    AppLocalizations texts,
    AnalysisContinuationProgress progress,
  ) => progress.memoryStoppedCount > 0
      ? texts.notificationMemoryDetail
      : progress.finishedCount > 0 && progress.failedCount > 0
      ? texts.analysisStatusFailedCount(progress.failedCount)
      : null;
}

/// 앱 밖 이어 가기 네이티브 연결: 시작·진행 갱신·끝내기, 완료 알림, 네이티브 사건
abstract interface class AnalysisContinuationPlatform {
  Stream<AnalysisContinuationNativeEvent> get events;

  /// 앱 밖 이어 가기 시작 (앱이 앞에 있을 때만 호출), 실제로 쓸 수 있는 방식과 못 쓰는 사유를 돌려줌
  Future<AnalysisContinuationStartResult> start(
    AnalysisContinuationProgress progress,
  );

  Future<void> update(AnalysisContinuationProgress progress);

  Future<void> stop();

  /// 로컬 알림 한 건 (권한 확인은 호출하는 쪽)
  Future<void> showNotification({required String title, String? detail});
}
