import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';

/// 분석 예상 시간: 초, 이 기기 기록으로 계산했는지 (false 면 #166 추정 비율), 기록이 크게 다를 때의 범위 (아니면 null)
typedef AnalysisDurationEstimate = ({
  double seconds,
  bool isMeasuredOnDevice,
  ({double lowSeconds, double highSeconds})? range,
});

/// 분석 예상 시간 계산: 영상 길이 x 영상 1초당 분석 초
/// 비율 출처 2개: 이 기기에서 같은 방식으로 끝난 분석 기록 평균 > 없으면 #166 추정 비율 (규칙은 추정 비율 없음 > null)
/// 기록 없는 Android 는 추정 비율이 실측과 크게 달라 화면에 시간을 말하지 않음 (#517)
abstract final class AnalysisDurationEstimator {
  // #166 실기기 추정 (읽기 패턴 비용 기준): 23.6초 영상에서 타격음 주변 약 146초, 영상 전체 약 832초
  static const double _referenceVideoSeconds = 23.6;
  static const double _aroundImpactSoundSecondsPerVideoSecond =
      146 / _referenceVideoSeconds;
  static const double _wholeVideoSecondsPerVideoSecond =
      832 / _referenceVideoSeconds;
  // Galaxy S10e 실측 중 가장 작은 비율 (1080p 15.4초 영상 약 170초, #675): 긴 영상 확인 판단에만 씀
  static const double _androidWarningSecondsPerVideoSecond = 170 / 15.4;

  // 기록의 가장 큰 값이 가장 작은 값의 이 배를 넘으면 범위로 말함
  static const double rangeSpreadRatio = 1.3;

  // 방식마다 남기는 최근 기록 수 (오래된 기기 상태는 밀어냄)
  static const int maximumRecordCountPerMethod = 5;

  // "평소"를 말할 수 있는 최소 기록 수
  static const int minimumRecordCountForUsual = 2;

  // "평소보다 오래" 조건 2개: 가장 오래 걸린 기록의 이 배를 넘고, 그보다 이만큼 더 지남
  // (짧은 영상은 길이와 무관하게 드는 시간이 있어 배수만으로는 쉽게 넘음)
  static const double slowerThanUsualRatio = 1.2;
  static const Duration slowerThanUsualMargin = Duration(seconds: 60);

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
        range: _rangeOf(recordedSecondsPerVideoSecond, videoDurationSeconds),
      );
    }
    final double? fallbackRatio = _fallbackSecondsPerVideoSecond(
      methodSettings,
    );
    if (fallbackRatio == null || _isAndroid) return null;
    return (
      seconds: fallbackRatio * videoDurationSeconds,
      isMeasuredOnDevice: false,
      range: null,
    );
  }

  static ({double lowSeconds, double highSeconds})? _rangeOf(
    List<double> ratios,
    double videoDurationSeconds,
  ) {
    final double low = ratios.reduce(math.min);
    final double high = ratios.reduce(math.max);
    if (high <= low * rangeSpreadRatio) return null;
    return (
      lowSeconds: low * videoDurationSeconds,
      highSeconds: high * videoDurationSeconds,
    );
  }

  /// 이 기기 기록 중 가장 오래 걸린 비율로 본 시간 (기록이 minimumRecordCountForUsual 건 미만이거나 영상 길이가 없으면 null)
  static Duration? longestRecorded({
    required double videoDurationSeconds,
    required List<double> recordedSecondsPerVideoSecond,
  }) {
    if (videoDurationSeconds <= 0 ||
        recordedSecondsPerVideoSecond.length < minimumRecordCountForUsual) {
      return null;
    }
    final double seconds =
        recordedSecondsPerVideoSecond.reduce(math.max) * videoDurationSeconds;
    return Duration(seconds: seconds.round());
  }

  /// 긴 영상 확인용 초: 예상 시간 > 기록 없는 Android 는 실측 하한으로 어림 (숫자로 보이지 않음)
  static double? toWarningSeconds({
    required AnalysisMethodSettings methodSettings,
    required double videoDurationSeconds,
    required AnalysisDurationEstimate? estimate,
  }) {
    if (estimate != null) return estimate.seconds;
    final double? fallbackRatio = _fallbackSecondsPerVideoSecond(
      methodSettings,
    );
    if (fallbackRatio == null || !_isAndroid) return null;
    return math.max(fallbackRatio, _androidWarningSecondsPerVideoSecond) *
        videoDurationSeconds;
  }

  static bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  /// 기록 전 비율: 학습 모델은 찾는 범위별 #166 추정, 규칙은 근거 수치 없음
  static double? _fallbackSecondsPerVideoSecond(
    AnalysisMethodSettings methodSettings,
  ) {
    if (!methodSettings.isBallModelUsed) return null;
    return methodSettings.isWholeVideoSearched
        ? _wholeVideoSecondsPerVideoSecond
        : _aroundImpactSoundSecondsPerVideoSecond;
  }

  /// 지난 시간이 평소보다 오래인지 (longest: 이 기기의 가장 오래 걸린 기록으로 본 시간)
  static bool isSlowerThanUsual({
    required Duration elapsed,
    required Duration longest,
  }) =>
      elapsed > longest * slowerThanUsualRatio &&
      elapsed - longest >= slowerThanUsualMargin;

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
