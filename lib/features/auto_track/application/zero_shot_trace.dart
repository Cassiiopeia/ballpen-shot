/// 타구 0개일 때 남기는 단계별 판단값: 소리 점수, 정지 공 히트맵 최고값, 발밑 탐색 영역
class ZeroShotTrace {
  // 로그 한 줄에 싣는 영역 수 상한 (소리 후보 창 수와 같음)
  static const int maximumFootAreas = 6;

  List<double> soundScores = const <double>[];
  double? _restPeak;
  final List<String> _footAreas = <String>[];

  /// 정지 공 모델 히트맵 한 장의 값 > 지금까지 최고값
  void addRestHeatmap(List<double> heatmap) {
    double peak = _restPeak ?? 0;
    for (final double score in heatmap) {
      if (score > peak) peak = score;
    }
    _restPeak = peak;
  }

  /// 발밑 탐색 영역 (원본 px)
  void addFootArea({
    required int left,
    required int top,
    required int width,
    required int height,
  }) {
    if (_footAreas.length >= maximumFootAreas) return;
    _footAreas.add('$left,$top ${width}x$height');
  }

  /// 거치지 않은 단계는 '-'
  String describe() {
    final String sound = soundScores
        .map((double score) => score.toStringAsFixed(2))
        .join(',');
    return 'zero shot : sound=${sound.isEmpty ? '-' : sound}'
        ' restPeak=${_restPeak?.toStringAsFixed(2) ?? '-'}'
        ' footAreas=${_footAreas.isEmpty ? '-' : _footAreas.join('|')}';
  }
}
