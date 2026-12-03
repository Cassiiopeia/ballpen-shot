/// 정지한 공 후보: 위치·지름(분석 해상도 픽셀)과 정지해 있던 거친 표본 구간
class RestBall {
  const RestBall({
    required this.centerX,
    required this.centerY,
    required this.diameter,
    required this.firstCoarseIndex,
    required this.endCoarseIndex,
    this.isWeaklySupported = false,
  });

  final double centerX;
  final double centerY;
  final double diameter;
  final int firstCoarseIndex;
  // 정지 구간 끝 (미포함)
  final int endCoarseIndex;
  // 약한 밝기 기준 창을 이어야 정지 시간이 채워짐 (타구 확정에는 쓰지 않음)
  final bool isWeaklySupported;
}
