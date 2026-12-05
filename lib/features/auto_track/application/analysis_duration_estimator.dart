import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';

/// 분석 예상 시간: 초, 이 기기 기록으로 계산했는지 (false 면 #166 추정 비율)
typedef AnalysisDurationEstimate = ({double seconds, bool isMeasuredOnDevice});

/// 분석 예상 시간 계산: 영상 길이 x 영상 1초당 분석 초
/// 비율 출처 2개: 이 기기에서 같은 방식으로 끝난 분석 기록 평균 > 없으면 #166 추정 비율 (규칙은 추정 비율 없음 > null)
abstract final class AnalysisDurationEstimator {
  // #166 실기기 추정 (읽기 패턴 비용 기준): 23.6초 영상에서 타격음 주변 약 146초, 영상 전체 약 832초
  static const double _referenceVideoSeconds = 23.6;
  static const double _aroundImpactSoundSecondsPerVideoSecond =
      146 / _referenceVideoSeconds;
  static const double _wholeVideoSecondsPerVideoSecond =
      832 / _referenceVideoSeconds;

  // 방식마다 남기는 최근 기록 수 (오래된 기기 상태는 밀어냄)
  static const int maximumRecordCountPerMethod = 5;

  /// 예상 시간 (영상 길이를 모르거나 근거 비율이 없으면 null)
  static AnalysisDurationEstimate? estimate({
    required AnalysisMethodSettings methodSettings,
    required double videoDurationSeconds,
    required List<double> recordedSecondsPerVideoSecond,
  }) {
    if (videoDurationSeconds <= 0) return null;
    if (recordedSecondsPerVideoSecond.isNotEmpty) {
      final double averageRatio =
          recordedSecondsPerVideoSecond.reduce(
            (double sum, double ratio) => sum + ratio,
          ) /
          recordedSecondsPerVideoSecond.length;
      return (
        seconds: averageRatio * videoDurationSeconds,
        isMeasuredOnDevice: true,
      );
    }
    final double? fallbackRatio = _fallbackSecondsPerVideoSecond(
      methodSettings,
    );
    if (fallbackRatio == null) return null;
    return (
      seconds: fallbackRatio * videoDurationSeconds,
      isMeasuredOnDevice: false,
    );
  }

  /// 기록 전 비율: 학습 모델은 찾는 범위별 #166 추정, 규칙은 근거 수치 없음
  static double? _fallbackSecondsPerVideoSecond(
    AnalysisMethodSettings methodSettings,
  ) {
    if (!methodSettings.isBallModelUsed) return null;
    return methodSettings.isWholeVideoSearched
        ? _wholeVideoSecondsPerVideoSecond
        : _aroundImpactSoundSecondsPerVideoSecond;
  }

  /// 끝난 분석 1건 > 영상 1초당 분석 초 (분석 시간·영상 길이가 0 이하면 null)
  static double? toSecondsPerVideoSecond({
    required int analysisMilliseconds,
    required double videoDurationSeconds,
  }) {
    if (analysisMilliseconds <= 0 || videoDurationSeconds <= 0) return null;
    return analysisMilliseconds / 1000 / videoDurationSeconds;
  }

  /// 기록 추가 > 최근 maximumRecordCountPerMethod 건만 유지
  static List<double> appendRecord(List<double> records, double ratio) {
    final List<double> appended = <double>[...records, ratio];
    final int overflowCount = appended.length - maximumRecordCountPerMethod;
    return overflowCount > 0 ? appended.sublist(overflowCount) : appended;
  }
}
