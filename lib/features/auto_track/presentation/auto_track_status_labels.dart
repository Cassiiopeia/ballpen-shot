import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/format/duration_label_formatter.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';

/// 자동 분석 단계·대기·실패 문구 단일 원본: 화면 단계 3개(이름·짧은 이름), 지금 하는 일, 시간, 대기, 남은 수, 실패 사유 한 줄
/// 편집 화면 분석 표시와 분석 목록(AnalysisStatusLabels)이 같이 씀 (용어표 docs/glossary.md)
abstract final class AutoTrackStatusLabels {
  // 화면에 보이는 단계 3개: 공 찾기 > 타격 순간 확인 > 궤적 그리기
  static const List<String> stepTitles = <String>[
    '공 찾는 중',
    '치는 순간 확인',
    '궤적 그리는 중',
  ];
  static const List<String> stepShortLabels = <String>['공 찾기', '치는 순간', '궤적'];
  static const String waitingTitle = '분석 대기 중';
  // 편집 화면 작은 분석 표시 (접힌 알약): 대기, 실패
  static const String waitingPillLabel = '분석 대기';
  static const String failedPillLabel = '분석 실패';

  /// 분석 단계 > 화면 단계 번호 (소리 분석은 공 찾기에 포함)
  static int toStepIndex(AutoTrackStage stage) => switch (stage) {
    AutoTrackStage.readingSound || AutoTrackStage.findingBall => 0,
    AutoTrackStage.confirmingImpact => 1,
    AutoTrackStage.buildingTrajectory => 2,
  };

  static String toStepTitle(AutoTrackStage stage) =>
      stepTitles[toStepIndex(stage)];

  /// 분석 중 한 줄: 단계 · 진행률
  static String formatAnalyzing(AnalysisProgress progress) =>
      '${toStepTitle(progress.stage)} · ${formatPercent(progress)}';

  /// 접힌 알약: "분석 42%"
  static String formatAnalyzingPill(AnalysisProgress progress) =>
      '분석 ${formatPercent(progress)}';

  // 접힌 알약 뒤 닫기 동작: 분석 대기열 분석(닫아도 계속), 편집 화면 안 분석(샷 생성 실패 > 닫으면 취소)
  static const String continuesAfterCloseLabel = '닫아도 계속돼요';
  static const String stopsOnCloseLabel = '닫으면 분석이 멈춰요';

  /// 알약 문구 + 닫기 동작: "분석 42% · 닫아도 계속돼요"
  static String withCloseBehavior(
    String pillLabel, {
    required bool isContinuedAfterClose,
  }) =>
      '$pillLabel · ${isContinuedAfterClose ? continuesAfterCloseLabel : stopsOnCloseLabel}';

  /// 초안 타구가 있는 접힌 알약 (#314): 찾는 중 "타구 1개 찾음 · 계속 찾는 중 41%", 다듬는 중 "타구 2개 · 다듬는 중 92%"
  static String formatDraftPill(int draftCount, AnalysisProgress progress) =>
      progress.stage == AutoTrackStage.buildingTrajectory
      ? '타구 $draftCount개 · 다듬는 중 ${formatPercent(progress)}'
      : '타구 $draftCount개 찾음 · 계속 찾는 중 ${formatPercent(progress)}';

  static String formatPercent(AnalysisProgress progress) =>
      PercentLabelFormatter.format(progress.fraction);

  /// 세부 단계 > 지금 하는 일 한 줄 (펼친 분석 표시)
  static String toActivityLine(AutoTrackStage stage) => switch (stage) {
    AutoTrackStage.readingSound => '소리에서 타격음을 찾고 있어요',
    AutoTrackStage.findingBall => '영상에서 공이 놓인 자리를 찾고 있어요',
    AutoTrackStage.confirmingImpact => '공이 떠나는 순간을 확인하고 있어요',
    AutoTrackStage.buildingTrajectory => '날아간 길을 따라 궤적을 만들고 있어요',
  };

  static String formatElapsed(Duration elapsed) =>
      '${DurationLabelFormatter.format(elapsed)} 지남';

  static String formatEstimatedRemaining(Duration remaining) =>
      '약 ${DurationLabelFormatter.format(remaining)} 남음';

  /// 앞에 남은 분석 수 > 대기 제목 (남은 것이 없으면 수 생략)
  static String formatWaitingAhead(int aheadCount) =>
      aheadCount > 0 ? '앞에 $aheadCount개 분석 중' : waitingTitle;

  static String formatRemaining(int remainingCount) => '남은 영상 $remainingCount개';

  /// 실패 사유 > 한 줄 (사유를 모르면 일반 문구)
  static String toFailureLine(FailureReason? reason) => switch (reason) {
    FailureReason.timeout => '시간 안에 분석하지 못했어요',
    FailureReason.fileAccess => '영상 파일을 읽지 못했어요',
    FailureReason.invalidData => '영상 형식을 읽지 못했어요',
    FailureReason.platformCall => '영상을 열지 못했어요',
    FailureReason.incompleteOperation => '분석을 끝내지 못했어요',
    FailureReason.invalidState ||
    FailureReason.unknown ||
    null => '영상을 분석하지 못했어요',
  };
}
