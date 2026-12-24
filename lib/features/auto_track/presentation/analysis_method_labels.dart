import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 방식 코드 > 문구: 선택지 이름, 직접 설정 항목, 예상 시간 (용어표 docs/l10n/glossary.md)
/// 편집 화면 분석 탭과 설정 화면이 같이 씀
abstract final class AnalysisMethodLabels {
  static String toModeLabel(
    AppLocalizations texts,
    AnalysisAccuracyMode mode,
  ) => switch (mode) {
    AnalysisAccuracyMode.quickest => texts.analysisQuickest,
    AnalysisAccuracyMode.fast => texts.analysisFast,
    AnalysisAccuracyMode.best => texts.analysisBest,
  };

  // 설정 화면 단계 설명 한 줄
  static String toModeDescription(
    AppLocalizations texts,
    AnalysisAccuracyMode mode,
  ) => switch (mode) {
    AnalysisAccuracyMode.quickest => texts.analysisQuickestDescription,
    AnalysisAccuracyMode.fast => texts.analysisFastDescription,
    AnalysisAccuracyMode.best => texts.analysisBestDescription,
  };

  static String toSearchMethodLabel(
    AppLocalizations texts,
    BallSearchMethod method,
  ) => switch (method) {
    BallSearchMethod.rules => texts.analysisMethodRules,
    BallSearchMethod.model => texts.analysisMethodModel,
  };

  // 직접 설정 항목 아래 한 줄: 고른 선택지의 설명 (#634)
  static String toSearchMethodDescription(
    AppLocalizations texts,
    BallSearchMethod method,
  ) => switch (method) {
    BallSearchMethod.rules => texts.analysisQuickestDescription,
    BallSearchMethod.model => texts.analysisSearchMethodDescription,
  };

  static String toSearchRangeDescription(
    AppLocalizations texts,
    BallSearchRange range,
  ) => switch (range) {
    BallSearchRange.aroundImpactSound => texts.analysisFastDescription,
    BallSearchRange.wholeVideo => texts.analysisSearchRangeDescription,
  };

  static String toSearchRangeLabel(
    AppLocalizations texts,
    BallSearchRange range,
  ) => switch (range) {
    BallSearchRange.aroundImpactSound => texts.analysisRangeAroundImpact,
    BallSearchRange.wholeVideo => texts.analysisRangeWholeVideo,
  };

  static String toRestBallCheckLabel(
    AppLocalizations texts,
    RestBallCheckLength length,
  ) => switch (length) {
    RestBallCheckLength.twoSeconds => texts.analysisRestShort,
    RestBallCheckLength.twentySeconds => texts.analysisRestLong,
  };

  /// 결과 키 > 프리셋 이름 (프리셋에 없는 조합은 "직접 설정", 모르는 키면 null)
  static String? toResultKeyLabel(AppLocalizations texts, String resultKey) {
    final AnalysisMethodSettings? settings =
        AnalysisMethodSettings.fromResultKey(resultKey);
    if (settings == null) return null;
    final AnalysisAccuracyMode? preset = settings.matchingPreset;
    return preset == null ? texts.analysisCustom : toModeLabel(texts, preset);
  }

  /// 기준 영상 길이 > "23초 영상 기준"
  static String formatReferenceVideo(
    AppLocalizations texts,
    double videoDurationSeconds,
  ) => texts.analysisReferenceVideo(
    _formatDuration(texts, Duration(seconds: videoDurationSeconds.round())),
  );

  /// 예상 시간 > "약 3분" (1분 미만은 "1분 안쪽", 근거 없으면 "측정 전")
  static String formatEstimate(
    AppLocalizations texts,
    AnalysisDurationEstimate? estimate,
  ) {
    if (estimate == null) return texts.analysisUnmeasured;
    final int minutes = (estimate.seconds / Duration.secondsPerMinute).round();
    if (minutes < 1) return texts.analysisEstimateUnderMinute;
    return texts.analysisEstimateAbout(
      _formatDuration(texts, Duration(minutes: minutes)),
    );
  }

  /// 길이 > "1시간 2분", "3분 5초", "3분", "20초"
  static String _formatDuration(AppLocalizations texts, Duration duration) {
    final int hours = duration.inHours;
    final int minutes = duration.inMinutes % Duration.minutesPerHour;
    final int seconds = duration.inSeconds % Duration.secondsPerMinute;
    if (hours > 0) return texts.durationHoursMinutes(hours, minutes);
    if (minutes == 0) return texts.durationSeconds(seconds);
    return seconds > 0
        ? texts.durationMinutesSeconds(minutes, seconds)
        : texts.durationMinutes(minutes);
  }
}
