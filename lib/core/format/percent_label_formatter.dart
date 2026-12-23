/// 비율(0..1) > 백분율 문구 ("0.5" > "50%"), 범위 밖 값은 그대로 환산
abstract final class PercentLabelFormatter {
  // 비율 1 = 100%
  static const int percentScale = 100;

  static String format(double fraction) =>
      '${(fraction * percentScale).round()}%';

  /// 진행률 문구: 내림 (끝나기 전에는 100% 가 안 됨)
  static String formatProgress(double fraction) =>
      '${(fraction * percentScale + _roundingSlack).floor()}%';

  // 0.29 * 100 = 28.999... 같은 부동소수점 오차 보정
  static const double _roundingSlack = 1e-6;
}
