/// 정지한 공 후보: 위치·지름(분석 해상도 픽셀)과 정지해 있던 거친 표본 구간
class RestBall {
  const RestBall({
    required this.centerX,
    required this.centerY,
    required this.diameter,
    required this.firstCoarseIndex,
    required this.endCoarseIndex,
  });

  final double centerX;
  final double centerY;
  final double diameter;
  final int firstCoarseIndex;
  // 정지 구간 끝 (미포함)
  final int endCoarseIndex;
}
