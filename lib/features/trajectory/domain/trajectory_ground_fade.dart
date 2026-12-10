import 'dart:math' as math;

/// 지면 페이드: 출발점에서 잰 경로 길이 > 불투명도 (출발 구간이 땅에서 스며 나오듯)
/// 경로 길이 0~3% 투명 > 25%에서 불투명 (smoothstep), 페이드 구간은 캔버스 높이 18% 이하
abstract final class TrajectoryGroundFade {
  // 완전 투명 구간 끝, 불투명 도달 지점 (경로 전체 길이 대비)
  static const double _transparentPathRatio = 0.03;
  static const double _opaquePathRatio = 0.25;

  // 페이드 구간 길이 상한 (캔버스 높이 대비): 긴 궤적에서 선 절반이 옅어지지 않게
  static const double _maximumFadeCanvasHeightRatio = 0.18;

  // 땅에 붙은 선(땅볼)의 페이드 구간 길이 상한: 출발점 바로 앞만
  static const double _maximumGroundPathFadeCanvasHeightRatio = 0.03;

  /// (경로 전체 길이, 캔버스 높이) > 불투명 도달 지점까지의 길이 (픽셀)
  static double fadeEndLengthPixels({
    required double pathLengthPixels,
    required double canvasHeightPixels,
    bool isGroundPath = false,
  }) => math.min(
    pathLengthPixels * _opaquePathRatio,
    canvasHeightPixels *
        (isGroundPath
            ? _maximumGroundPathFadeCanvasHeightRatio
            : _maximumFadeCanvasHeightRatio),
  );

  /// 투명 구간 끝 길이 (불투명 도달 길이와 같은 비율로 줄어듦)
  static double fadeStartLengthPixels(double fadeEndLengthPixels) =>
      fadeEndLengthPixels * (_transparentPathRatio / _opaquePathRatio);

  /// 출발점에서 잰 길이 > 불투명도 (0 투명, 1 불투명, 페이드 구간이 0이면 항상 1)
  static double opacityAt(double lengthPixels, double fadeEndLengthPixels) {
    if (fadeEndLengthPixels <= 0) {
      return 1;
    }
    final fadeStartLength = fadeStartLengthPixels(fadeEndLengthPixels);
    final fadeRatio =
        ((lengthPixels - fadeStartLength) /
                (fadeEndLengthPixels - fadeStartLength))
            .clamp(0.0, 1.0);
    return fadeRatio * fadeRatio * (3 - 2 * fadeRatio);
  }
}
