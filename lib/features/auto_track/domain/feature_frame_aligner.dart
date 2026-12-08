import 'dart:typed_data';

import 'corner_feature_detector.dart';
import 'gray_frame.dart';
import 'optical_flow_pyramid.dart';
import 'plane_transform.dart';
import 'pyramid_lucas_kanade.dart';
import 'similarity_ransac_fitter.dart';

/// 정합 출발 프레임 (축소 회색): 코너·광류 피라미드는 처음 쓸 때 한 번 계산
class FeatureAlignmentFrame {
  FeatureAlignmentFrame(this.frame);

  final GrayFrame frame;
  late final List<FeaturePoint> corners = CornerFeatureDetector.detect(frame);
  late final OpticalFlowPyramid pyramid = OpticalFlowPyramid.build(
    frame,
    PyramidLucasKanade.maximumLevel,
  );
}

/// 두 프레임 직접 정합 (원본: flightlib _register_with_initial + _estimate_similarity)
/// 초기값으로 대상을 출발 좌표에 되돌림 > 코너 LK 왕복 검사 > RANSAC 닮음 잔차 > 초기값 x 잔차
abstract final class FeatureFrameAligner {
  // 인라이어 최소 수·비율, LK 왕복 오차 상한 (축소 px) (flightlib 값)
  static const int minimumInlierCount = 25;
  static const double minimumInlierRatio = 0.35;
  static const double maximumRoundTripErrorPixels = 1;

  /// 출발 > 대상 변환과 인라이어 수 (실패는 null)
  static SimilarityFit? alignWithInitial(
    FeatureAlignmentFrame source,
    GrayFrame target,
    PlaneTransform initial,
  ) {
    final GrayFrame unwarped = _unwarp(target, initial, source.frame);
    final SimilarityFit? residual = _estimateSimilarity(source, unwarped);
    if (residual == null) return null;
    return (
      transform: initial.after(residual.transform),
      inlierCount: residual.inlierCount,
    );
  }

  /// 코너 앞뒤 추적 > 왕복 오차 작은 점만 > RANSAC 닮음 (인라이어 부족은 null)
  static SimilarityFit? _estimateSimilarity(
    FeatureAlignmentFrame source,
    GrayFrame target,
  ) {
    final List<FeaturePoint> corners = source.corners;
    if (corners.length < minimumInlierCount) return null;
    final OpticalFlowPyramid targetPyramid = OpticalFlowPyramid.build(
      target,
      PyramidLucasKanade.maximumLevel,
    );
    final List<FeaturePoint?> moved = PyramidLucasKanade.track(
      source.pyramid,
      targetPyramid,
      corners,
    );
    final List<int> tracked = <int>[
      for (int index = 0; index < corners.length; index++)
        if (moved[index] != null) index,
    ];
    final List<FeaturePoint?> back = PyramidLucasKanade.track(
      targetPyramid,
      source.pyramid,
      <FeaturePoint>[for (final int index in tracked) moved[index]!],
    );
    final List<FeaturePoint> goodFrom = <FeaturePoint>[];
    final List<FeaturePoint> goodTo = <FeaturePoint>[];
    for (int position = 0; position < tracked.length; position++) {
      final FeaturePoint? returned = back[position];
      final FeaturePoint start = corners[tracked[position]];
      if (returned == null || !_isWithinRoundTrip(start, returned)) {
        continue;
      }
      goodFrom.add(start);
      goodTo.add(moved[tracked[position]]!);
    }
    if (goodFrom.length < minimumInlierCount) return null;
    final SimilarityFit? fit = SimilarityRansacFitter.fit(goodFrom, goodTo);
    if (fit == null ||
        fit.inlierCount < minimumInlierCount ||
        fit.inlierCount < minimumInlierRatio * goodFrom.length) {
      return null;
    }
    return fit;
  }

  static bool _isWithinRoundTrip(FeaturePoint start, FeaturePoint returned) {
    final double dx = returned.x - start.x, dy = returned.y - start.y;
    return dx * dx + dy * dy <
        maximumRoundTripErrorPixels * maximumRoundTripErrorPixels;
  }

  /// 출발 좌표 (x, y) 화소 = 대상의 initial(x, y) 밝기 (쌍선형, 화면 밖 이웃은 0)
  static GrayFrame _unwarp(
    GrayFrame target,
    PlaneTransform initial,
    GrayFrame shape,
  ) {
    final int width = shape.width, height = shape.height;
    final Uint8List pixels = Uint8List(width * height);
    final List<double> m = initial.matrix;
    for (int row = 0; row < height; row++) {
      for (int column = 0; column < width; column++) {
        final double x = m[0] * column + m[1] * row + m[2];
        final double y = m[3] * column + m[4] * row + m[5];
        pixels[row * width + column] = _bilinear(target, x, y);
      }
    }
    return shape.withPixels(pixels);
  }

  static int _bilinear(GrayFrame frame, double x, double y) {
    final int left = x.floor(), top = y.floor();
    if (left < -1 || top < -1 || left >= frame.width || top >= frame.height) {
      return 0;
    }
    final double partX = x - left, partY = y - top;
    final double interpolated =
        (_pixelAt(frame, left, top) * (1 - partX) +
                _pixelAt(frame, left + 1, top) * partX) *
            (1 - partY) +
        (_pixelAt(frame, left, top + 1) * (1 - partX) +
                _pixelAt(frame, left + 1, top + 1) * partX) *
            partY;
    return interpolated.round().clamp(0, 255);
  }

  /// 화소 밝기 (화면 밖은 0)
  static double _pixelAt(GrayFrame frame, int column, int row) =>
      column < 0 || row < 0 || column >= frame.width || row >= frame.height
      ? 0
      : frame.pixels[row * frame.width + column].toDouble();
}
