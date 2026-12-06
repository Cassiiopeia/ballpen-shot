import 'dart:math' as math;
import 'dart:typed_data';

import 'flight_dot_settings.dart';
import 'flight_surround_noise.dart';
import 'float_plane_filters.dart';
import 'gray_frame.dart';
import 'plane_transform.dart';
import 'region_frame.dart';

/// 배경용 이웃 프레임: 화소와 현재 프레임 좌표 > 이웃 프레임 좌표 변환
typedef BackgroundNeighbor = ({
  GrayFrame frame,
  PlaneTransform currentToNeighbor,
});

/// 작은 점 응답 지도 (현재 프레임의 직사각형 영역): +밝은 점, -어두운 점, 국소 잡음 sigma 배수
/// 이웃 프레임을 현재 좌표로 다시 그림 > 중앙값 = 시간 배경 > 차분 > 점 크기 대역(DoG) > 잡음 정규화
abstract final class FlightDotResponse {
  // 변환을 무시해도 되는 이동량 (px): 고정 카메라는 다시 그리지 않음
  static const double negligibleShiftPixels = 0.05;
  static const double negligibleLinearChange = 1e-5;

  /// 이웃이 2개 미만이면 null. 결과는 area 크기 (가장자리 흐림 여유는 호출부가 area에 포함)
  static Float32List? measure(
    GrayFrame current,
    List<BackgroundNeighbor> neighbors,
    PixelRegion area,
  ) {
    if (neighbors.length < 2) return null;
    final int width = area.width, height = area.height;
    final Float32List background = _medianBackground(neighbors, area);
    final Float32List difference = Float32List(width * height);
    final Float32List strongDifference = Float32List(width * height);
    for (int row = 0; row < height; row++) {
      final int start = (area.top + row) * current.width + area.left;
      for (int column = 0; column < width; column++) {
        final int index = row * width + column;
        final double level = current.pixels[start + column] - background[index];
        difference[index] = level;
        final double magnitude = level < 0 ? -level : level;
        strongDifference[index] =
            magnitude > FlightDotSettings.movingObjectMinimumDifference
            ? magnitude
            : 0;
      }
    }
    // 점 크기 대역 통과
    final Float32List band = FloatPlaneFilters.blurSigmaOne(
      difference,
      width,
      height,
    );
    final Float32List wide = FloatPlaneFilters.boxGaussian(
      difference,
      width,
      height,
      FlightDotSettings.dotSigmaLarge,
    );
    final Float32List bandMagnitude = Float32List(band.length);
    for (int index = 0; index < band.length; index++) {
      final double level = band[index] - wide[index];
      band[index] = level;
      bandMagnitude[index] = level < 0 ? -level : level;
    }
    // 잡음 3종: 국소 잡음(잔디 결), 정렬 오차(배경 경계), 큰 움직임(골퍼·클럽)
    // 국소 잡음·큰 움직임은 공 크기 둘레 밖에서만 셈 (공 자신의 응답·차이 제외)
    final Float32List localNoise = FlightSurroundNoise.excludeOwnFootprint(
      _smoothField(
        bandMagnitude,
        width,
        height,
        FlightDotSettings.localNoiseSigma,
      ),
      bandMagnitude,
      width,
      height,
      FlightDotSettings.localNoiseSigma,
    );
    final Float32List edgeNoise = _edgeNoise(background, width, height);
    final Float32List movingNoise = FlightSurroundNoise.excludeOwnFootprint(
      _smoothField(
        strongDifference,
        width,
        height,
        FlightDotSettings.movingObjectSigma,
      ),
      strongDifference,
      width,
      height,
      FlightDotSettings.movingObjectSigma,
    );
    for (int index = 0; index < band.length; index++) {
      final double local =
          FlightDotSettings.localNoiseGain * localNoise[index] +
          FlightDotSettings.noiseFloor;
      final double edge = edgeNoise[index];
      final double moving = movingNoise[index];
      band[index] /= math.sqrt(local * local + edge * edge + moving * moving);
    }
    return band;
  }

  /// 이웃을 현재 좌표로 다시 그린 값의 화소별 중앙값
  static Float32List _medianBackground(
    List<BackgroundNeighbor> neighbors,
    PixelRegion area,
  ) {
    final List<Float32List> samples = <Float32List>[
      for (final BackgroundNeighbor neighbor in neighbors)
        _sample(neighbor, area),
    ];
    final Float32List background = Float32List(area.width * area.height);
    if (samples.length == 4) {
      // 4개: 가운데 둘 평균 = (합 - 최소 - 최대) / 2
      final Float32List a = samples[0], b = samples[1];
      final Float32List c = samples[2], d = samples[3];
      for (int index = 0; index < background.length; index++) {
        final double first = a[index], second = b[index];
        final double third = c[index], fourth = d[index];
        final double lowPair = first < second ? first : second;
        final double highPair = first < second ? second : first;
        final double lowOther = third < fourth ? third : fourth;
        final double highOther = third < fourth ? fourth : third;
        background[index] =
            (first +
                second +
                third +
                fourth -
                (lowPair < lowOther ? lowPair : lowOther) -
                (highPair > highOther ? highPair : highOther)) /
            2;
      }
      return background;
    }
    for (int index = 0; index < background.length; index++) {
      double sum = 0, minimum = double.infinity, maximum = -double.infinity;
      for (final Float32List sample in samples) {
        final double level = sample[index];
        sum += level;
        if (level < minimum) minimum = level;
        if (level > maximum) maximum = level;
      }
      // 이웃 2개: 평균, 3개: 가운데
      background[index] = samples.length == 2
          ? sum / 2
          : sum - minimum - maximum;
    }
    return background;
  }

  /// 이웃 프레임을 현재 좌표 영역으로 다시 그림 (쌍선형, 가장자리 복제)
  static Float32List _sample(BackgroundNeighbor neighbor, PixelRegion area) {
    final GrayFrame source = neighbor.frame;
    final Uint8List from = source.pixels;
    final int sourceWidth = source.width;
    final List<double> m = neighbor.currentToNeighbor.matrix;
    final Float32List sampled = Float32List(area.width * area.height);
    if (_isNegligible(m)) {
      for (int row = 0; row < area.height; row++) {
        final int start = (area.top + row) * sourceWidth + area.left;
        for (int column = 0; column < area.width; column++) {
          sampled[row * area.width + column] = from[start + column].toDouble();
        }
      }
      return sampled;
    }
    final double maximumU = sourceWidth - 1.001;
    final double maximumV = source.height - 1.001;
    final bool isAffine = m[6] == 0 && m[7] == 0 && m[8] == 1;
    for (int row = 0; row < area.height; row++) {
      final double y = (area.top + row).toDouble();
      // 아핀 변환은 행 안에서 열마다 같은 증분, 원근 변환은 화소마다 나눔
      double u = m[0] * area.left + m[1] * y + m[2];
      double v = m[3] * area.left + m[4] * y + m[5];
      double w = m[6] * area.left + m[7] * y + m[8];
      for (
        int column = 0;
        column < area.width;
        column++, u += m[0], v += m[3], w += m[6]
      ) {
        final double projectedU = isAffine ? u : u / w;
        final double projectedV = isAffine ? v : v / w;
        final double clampedU = projectedU < 0
            ? 0
            : (projectedU > maximumU ? maximumU : projectedU);
        final double clampedV = projectedV < 0
            ? 0
            : (projectedV > maximumV ? maximumV : projectedV);
        final int wholeU = clampedU.toInt(), wholeV = clampedV.toInt();
        final double partU = clampedU - wholeU, partV = clampedV - wholeV;
        final int index = wholeV * sourceWidth + wholeU;
        final double upper =
            from[index] + (from[index + 1] - from[index]) * partU;
        final double lower =
            from[index + sourceWidth] +
            (from[index + sourceWidth + 1] - from[index + sourceWidth]) * partU;
        sampled[row * area.width + column] = upper + (lower - upper) * partV;
      }
    }
    return sampled;
  }

  static bool _isNegligible(List<double> m) =>
      m[6] == 0 &&
      m[7] == 0 &&
      (m[0] - 1).abs() < negligibleLinearChange &&
      (m[4] - 1).abs() < negligibleLinearChange &&
      m[1].abs() < negligibleLinearChange &&
      m[3].abs() < negligibleLinearChange &&
      m[2].abs() < negligibleShiftPixels &&
      m[5].abs() < negligibleShiftPixels;

  /// 넓게 흐린 값: 축소 > 흐림 > 확대
  static Float32List _smoothField(
    Float32List source,
    int width,
    int height,
    double sigma,
  ) {
    const int factor = FlightDotSettings.smoothFieldShrinkFactor;
    final int smallWidth = (width + factor - 1) ~/ factor;
    final int smallHeight = (height + factor - 1) ~/ factor;
    return FloatPlaneFilters.enlargeBilinear(
      FloatPlaneFilters.boxGaussian(
        FloatPlaneFilters.shrinkMean(source, width, height, factor),
        smallWidth,
        smallHeight,
        sigma / factor,
      ),
      factor,
      width,
      height,
    );
  }

  /// 정렬 오차 잡음: 흐린 배경의 기울기 크기(Sobel / 8) 3x3 팽창 x 정렬 오차
  static Float32List _edgeNoise(Float32List background, int width, int height) {
    final Float32List smooth = FloatPlaneFilters.blurSigmaOne(
      background,
      width,
      height,
    );
    final Float32List magnitude = Float32List(background.length);
    for (int row = 1; row < height - 1; row++) {
      for (int column = 1; column < width - 1; column++) {
        final int index = row * width + column;
        final double upperRight = smooth[index - width + 1];
        final double lowerLeft = smooth[index + width - 1];
        final double upperLeft = smooth[index - width - 1];
        final double lowerRight = smooth[index + width + 1];
        final double gradientX =
            (upperRight +
                2 * smooth[index + 1] +
                lowerRight -
                upperLeft -
                2 * smooth[index - 1] -
                lowerLeft) /
            8;
        final double gradientY =
            (lowerLeft +
                2 * smooth[index + width] +
                lowerRight -
                upperLeft -
                2 * smooth[index - width] -
                upperRight) /
            8;
        magnitude[index] =
            math.sqrt(gradientX * gradientX + gradientY * gradientY) *
            FlightDotSettings.registrationErrorPixels;
      }
    }
    return FloatPlaneFilters.dilateThreeByThree(magnitude, width, height);
  }
}
