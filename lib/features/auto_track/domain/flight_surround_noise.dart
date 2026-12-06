import 'dart:math' as math;
import 'dart:typed_data';

/// 점 응답 잡음(국소 잡음·큰 움직임)에서 화소 자신의 둘레(공 크기 상자) 몫을 뺌 (#238): 둘레 바깥 값만으로 잡음을 셈
/// 지름 7~8px 공은 자기 차이·응답이 잡음을 키워 응답이 문턱 아래로 눌림. 넓은 물체·고른 잔디 결은 비율 보정으로 원래 값 유지
abstract final class FlightSurroundNoise {
  // 빼는 둘레 상자 반폭 (px): 공 반지름 4px + 번짐 1px
  static const int ownFootprintHalfPixels = 5;

  /// smoothed(= source 가우시안 sigma 흐림) > 둘레 상자 몫을 뺀 값 / (1 - 상자 비중), 0 아래는 0
  static Float32List excludeOwnFootprint(
    Float32List smoothed,
    Float32List source,
    int width,
    int height,
    double sigma,
  ) {
    final double footprintWeight = _footprintWeight(sigma);
    final double perPixelWeight =
        footprintWeight / math.pow(2 * ownFootprintHalfPixels + 1, 2);
    final Float64List integral = _buildIntegral(
      source,
      width,
      height,
    );
    final Float32List surround = Float32List(smoothed.length);
    final int stride = width + 1;
    for (int row = 0; row < height; row++) {
      final int top = math.max(0, row - ownFootprintHalfPixels);
      final int bottom = math.min(height, row + ownFootprintHalfPixels + 1);
      for (int column = 0; column < width; column++) {
        final int left = math.max(0, column - ownFootprintHalfPixels);
        final int right = math.min(width, column + ownFootprintHalfPixels + 1);
        final double footprintSum =
            integral[bottom * stride + right] -
            integral[top * stride + right] -
            integral[bottom * stride + left] +
            integral[top * stride + left];
        final int index = row * width + column;
        final double rest = smoothed[index] - footprintSum * perPixelWeight;
        surround[index] = rest <= 0 ? 0 : rest / (1 - footprintWeight);
      }
    }
    return surround;
  }

  /// 가우시안(sigma) 무게 중 가운데 상자(반폭 ownFootprintHalfPixels)가 차지하는 비중 (sigma 8: 약 0.26)
  static double _footprintWeight(double sigma) {
    double inside = 0, total = 0;
    final int reach = (sigma * 4).ceil();
    for (int offset = -reach; offset <= reach; offset++) {
      final double weight = math.exp(-offset * offset / (2 * sigma * sigma));
      total += weight;
      if (offset.abs() <= ownFootprintHalfPixels) inside += weight;
    }
    final double oneAxis = inside / total;
    return oneAxis * oneAxis;
  }

  /// 값 누적 합 ((width+1) x (height+1), 첫 행·열 0)
  static Float64List _buildIntegral(Float32List values, int width, int height) {
    final int stride = width + 1;
    final Float64List integral = Float64List(stride * (height + 1));
    for (int row = 0; row < height; row++) {
      double rowSum = 0;
      for (int column = 0; column < width; column++) {
        rowSum += values[row * width + column];
        integral[(row + 1) * stride + column + 1] =
            integral[row * stride + column + 1] + rowSum;
      }
    }
    return integral;
  }
}
