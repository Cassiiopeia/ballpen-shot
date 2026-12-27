import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/format/duration_label_formatter.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 자동 분석 단계·대기·실패 문구 단일 원본: 화면 단계 3개(이름·짧은 이름), 지금 하는 일, 시간, 대기, 남은 수, 실패 사유 한 줄
/// 편집 화면 분석 표시와 분석 목록(AnalysisStatusLabels)이 같이 씀 (용어표 docs/glossary.md)
abstract final class AutoTrackStatusLabels {
  // 편집 화면 작은 분석 표시 (접힌 알약): 대기, 실패
  static String toWaitingTitle(AppLocalizations texts) =>
      texts.analysisStatusWaitingTitle;
  static String toWaitingPillLabel(AppLocalizations texts) =>
      texts.analysisStatusWaiting;
  static String toFailedPillLabel(AppLocalizations texts) =>
      texts.analysisStatusFailedPill;

  // 화면에 보이는 단계 3개: 공 찾기 > 타격 순간 확인 > 궤적 그리기
  static List<String> toStepShortLabels(AppLocalizations texts) => <String>[
    texts.analysisStatusShortFinding,
    texts.analysisStatusShortImpact,
    texts.analysisStatusShortLine,
  ];

  /// 분석 단계 > 화면 단계 번호 (소리 분석은 공 찾기에 포함)
  static int toStepIndex(AutoTrackStage stage) => switch (stage) {
    AutoTrackStage.readingSound || AutoTrackStage.findingBall => 0,
    AutoTrackStage.confirmingImpact => 1,
    AutoTrackStage.buildingTrajectory => 2,
  };

  static String toStepTitle(AppLocalizations texts, AutoTrackStage stage) =>
      switch (toStepIndex(stage)) {
        0 => texts.analysisStatusStepFinding,
        1 => texts.analysisStatusStepImpact,
        _ => texts.analysisStatusStepDrawing,
      };

  /// 분석 중 한 줄: 단계 · 진행률
  static String formatAnalyzing(
    AppLocalizations texts,
    AnalysisProgress progress,
  ) => '${toStepTitle(texts, progress.stage)} · ${formatPercent(progress)}';

  /// 접힌 알약: "분석 42%"
  static String formatAnalyzingPill(
    AppLocalizations texts,
    AnalysisProgress progress,
  ) => texts.analysisStatusPercent(formatPercent(progress));

  /// 알약 문구 + 닫기 동작: "분석 42% · 다른 앱을 써도 계속 분석해요"
  // 앱 밖에서도 계속: 분석 대기열 분석. 앱을 켜 둬야 함: 편집 화면 안 분석(샷 생성 실패)
  static String withCloseBehavior(
    AppLocalizations texts,
    String pillLabel, {
    required bool isContinuedAfterClose,
  }) =>
      '$pillLabel · ${isContinuedAfterClose ? texts.commonAnalysisContinues : texts.commonAnalysisNeedsApp}';

  /// 초안 타구가 있는 접힌 알약 (#314): "타구 2개 · 92%"
  static String formatDraftPill(
    AppLocalizations texts,
    int draftCount,
    AnalysisProgress progress,
  ) =>
      '${texts.analysisStatusShotCount(draftCount)} · ${formatPercent(progress)}';

  // 분석이 메모리를 기다리며 쉬는 중: 앱은 기다릴 뿐이고 스스로 이어짐 (실패 문구가 아님)
  static String toPausedForMemoryLine(AppLocalizations texts) =>
      texts.analysisStatusPausedForMemory;

  /// 멈춘 분석 한 줄: "잠시 멈춤 · 45%" (단계 이름 대신, 진행률은 그대로)
  static String formatPausedProgress(
    AppLocalizations texts,
    AnalysisProgress progress,
  ) => '${texts.analysisStatusPaused} · ${formatPercent(progress)}';

  static String formatPercent(AnalysisProgress progress) =>
      PercentLabelFormatter.formatProgress(progress.fraction);

  /// 세부 단계 > 지금 하는 일 한 줄 (펼친 분석 표시)
  static String toActivityLine(AppLocalizations texts, AutoTrackStage stage) =>
      toStepTitle(texts, stage);

  static String formatElapsed(AppLocalizations texts, Duration elapsed) => texts
      .analysisStatusElapsed(DurationLabelFormatter.format(texts, elapsed));

  static String formatEstimatedRemaining(
    AppLocalizations texts,
    Duration remaining,
  ) => texts.analysisStatusRemaining(
    DurationLabelFormatter.format(texts, remaining),
  );

  /// 시간 뒤에 안내를 같은 줄로: "약 4분 10초 남음 · 평소보다 오래 걸려요"
  static String withTimeNote(String timeLine, String? note) => note == null
      ? timeLine
      : timeLine.isEmpty
      ? note
      : '$timeLine · $note';

  /// 실패 사유 > 한 줄 (사유를 모르면 일반 문구)
  static String toFailureLine(AppLocalizations texts, FailureReason? reason) =>
      switch (reason) {
        FailureReason.timeout => texts.analysisStatusFailureTimeout,
        FailureReason.fileAccess => texts.analysisStatusFailureFile,
        FailureReason.invalidData => texts.analysisStatusFailureFormat,
        FailureReason.platformCall => texts.analysisStatusFailureOpen,
        FailureReason.incompleteOperation =>
          texts.analysisStatusFailureIncomplete,
        FailureReason.lowMemory => texts.analysisStatusFailureMemory,
        FailureReason.invalidState ||
        FailureReason.unknown ||
        null => texts.analysisStatusFailureUnknown,
      };
}
