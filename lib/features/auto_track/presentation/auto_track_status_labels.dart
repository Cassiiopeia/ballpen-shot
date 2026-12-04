import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';

/// 자동 분석 단계·대기·실패 문구 단일 원본: 화면 단계 3개(이름·짧은 이름), 대기, 남은 수, 실패 사유 한 줄
/// 편집 화면 상태 카드와 분석 목록(AnalysisStatusLabels)이 같이 씀 (용어표 docs/glossary.md)
abstract final class AutoTrackStatusLabels {
  // 화면에 보이는 단계 3개: 공 찾기 > 타격 순간 확인 > 궤적 그리기
  static const List<String> stepTitles = <String>[
    '공 찾는 중',
    '타격 순간 확인',
    '궤적 그리는 중',
  ];
  static const List<String> stepShortLabels = <String>['공 찾기', '타격 순간', '궤적'];
  static const String waitingTitle = '분석 대기 중';

  /// 분석 단계 > 화면 단계 번호 (소리 분석은 공 찾기에 포함)
  static int toStepIndex(AutoTrackStage stage) => switch (stage) {
    AutoTrackStage.readingSound || AutoTrackStage.findingBall => 0,
    AutoTrackStage.confirmingImpact => 1,
    AutoTrackStage.buildingTrajectory => 2,
  };

  static String toStepTitle(AutoTrackStage stage) =>
      stepTitles[toStepIndex(stage)];

  /// 분석 중 한 줄: 단계 · 진행률
  static String formatAnalyzing(AutoTrackStage stage, double progress) =>
      '${toStepTitle(stage)} · ${PercentLabelFormatter.format(progress)}';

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
