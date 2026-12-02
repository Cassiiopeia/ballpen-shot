/// 비율(0..1) > 백분율 문구 ("0.5" > "50%"), 범위 밖 값은 그대로 환산
abstract final class PercentLabelFormatter {
  // 비율 1 = 100%
  static const int percentScale = 100;

  static String format(double fraction) =>
      '${(fraction * percentScale).round()}%';
}
