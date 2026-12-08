import 'package:ballpen_shot/core/format/duration_label_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';

/// 분석 방식 문구 단일 원본: 선택지 이름, 직접 설정 3항목(이름·선택지·한 줄 설명), 예상 시간 (용어표 docs/glossary.md)
/// 편집 화면 분석 탭과 설정 화면이 같이 씀
abstract final class AnalysisMethodLabels {
  static const String title = '분석 방식';
  static const String customTitle = '직접 설정';
  static const String resultChangeBadge = '결과 바뀜';
  // 직접 설정이 프리셋 3개 어느 것과도 다를 때
  static const String newCombinationNotice = '프리셋에 없는 조합이라 정확도가 달라질 수 있어요';
  // 규칙으로 찾을 때 범위·거르기 항목 대신
  static const String modelOnlyItemsNotice = '찾는 범위와 디봇 거르기는 학습 모델일 때만 써요';
  // 예상 시간 근거가 없을 때 (규칙 분석 기록 전)
  static const String unmeasuredEstimate = '측정 전';

  static const String searchMethodTitle = '공 찾는 방법';
  static const String searchMethodDescription =
      '학습 모델은 실내·방송 영상에서 더 정확하고, 더 오래 걸려요';
  static const String searchRangeTitle = '찾는 범위';
  static const String searchRangeDescription =
      '영상 전체는 타격음이 안 잡힌 스윙도 찾고, 더 오래 걸려요';
  static const String restBallCheckTitle = '디봇·연습 스윙 거르기';
  static const String restBallCheckDescription =
      '떠난 자리에 공이 남아 있는지 보는 길이예요, 길수록 더 걸러요';

  static String toModeLabel(AnalysisAccuracyMode mode) => switch (mode) {
    AnalysisAccuracyMode.quickest => '가장 빠르게',
    AnalysisAccuracyMode.fast => '빠르게',
    AnalysisAccuracyMode.best => '가장 정확하게',
  };

  // 설정 화면 단계 설명 한 줄
  static String toModeDescription(AnalysisAccuracyMode mode) => switch (mode) {
    AnalysisAccuracyMode.quickest => '밝기와 움직임으로 공을 찾아요',
    AnalysisAccuracyMode.fast => '타격음 주변에서 공을 찾아요',
    AnalysisAccuracyMode.best => '영상 전체에서 꼼꼼히 찾아요',
  };

  static const String customDescription = '아래에서 고른 방법대로 찾아요';

  static String toSearchMethodLabel(BallSearchMethod method) =>
      switch (method) {
        BallSearchMethod.rules => '규칙',
        BallSearchMethod.model => '학습 모델',
      };

  static String toSearchRangeLabel(BallSearchRange range) => switch (range) {
    BallSearchRange.aroundImpactSound => '타격음 주변',
    BallSearchRange.wholeVideo => '영상 전체',
  };

  static String toRestBallCheckLabel(RestBallCheckLength length) =>
      switch (length) {
        RestBallCheckLength.twoSeconds => '보통 2초',
        RestBallCheckLength.twentySeconds => '꼼꼼히 20초',
      };

  /// 결과 키 > 프리셋 이름 (프리셋에 없는 조합은 "직접 설정", 모르는 키면 null)
  static String? toResultKeyLabel(String resultKey) {
    final AnalysisMethodSettings? settings =
        AnalysisMethodSettings.fromResultKey(resultKey);
    if (settings == null) return null;
    final AnalysisAccuracyMode? preset = settings.matchingPreset;
    return preset == null ? customTitle : toModeLabel(preset);
  }

  /// 기준 영상 길이 > "23초 영상 기준"
  static String formatReferenceVideo(double videoDurationSeconds) =>
      '${DurationLabelFormatter.format(Duration(seconds: videoDurationSeconds.round()))} 영상 기준';

  /// 예상 시간 > "약 3분" (1분 미만은 "1분 안쪽", 근거 없으면 "측정 전")
  static String formatEstimate(AnalysisDurationEstimate? estimate) {
    if (estimate == null) return unmeasuredEstimate;
    final int minutes = (estimate.seconds / Duration.secondsPerMinute).round();
    if (minutes < 1) return '1분 안쪽';
    return '약 ${DurationLabelFormatter.format(Duration(minutes: minutes))}';
  }
}
