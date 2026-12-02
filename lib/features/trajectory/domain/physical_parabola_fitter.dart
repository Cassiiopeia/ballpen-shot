import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/quadratic_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/weighted_polynomial_fit.dart';

/// 물리 포물선 피팅: 점 > 좌우는 등속, 위아래는 중력 포물선 (정점 1개, 되돌림 없음)
/// 조건 3개: x는 직선, y의 휨은 아래로 볼록(상승 > 정점 > 하강), 시작 접선은 위쪽 원뿔 안
abstract final class PhysicalParabolaFitter {
  /// parameters: 점별 매개변수(0..1 근처), 시작점 가중치 firstPointWeight
  static QuadraticPath fit({
    required List<Offset> points,
    required List<double> parameters,
    required double firstPointWeight,
    required double maximumAngleFromUpDegrees,
  }) {
    final List<double> weights = <double>[
      for (int index = 0; index < points.length; index++)
        index == 0 ? firstPointWeight : 1,
    ];
    final List<double> horizontalValues = <double>[
      for (final Offset point in points) point.dx,
    ];
    final List<double> verticalValues = <double>[
      for (final Offset point in points) point.dy,
    ];
    // 좌우: 직선 (반전 불가)
    final List<double> horizontal =
        WeightedPolynomialFit.fitLine(horizontalValues, parameters, weights) ??
        <double>[points.first.dx, 0];
    // 위아래: 2차 (휨 < 0이면 직선으로 낮춤)
    final List<double> quadratic =
        WeightedPolynomialFit.fitQuadratic(
          verticalValues,
          parameters,
          weights,
        ) ??
        <double>[points.first.dy, 0, 0];
    double verticalBase = quadratic[0];
    double verticalSlope = quadratic[1];
    double verticalBend = quadratic[2];
    if (verticalBend < 0) {
      final List<double> line =
          WeightedPolynomialFit.fitLine(verticalValues, parameters, weights) ??
          <double>[points.first.dy, 0];
      verticalBase = line[0];
      verticalSlope = line[1];
      verticalBend = 0;
    }
    // 시작 접선을 위쪽 원뿔 안으로: 수직 속도 <= -|수평 속도| / tan(최대 각)
    final double maximumSlope =
        -horizontal[1].abs() /
        math.tan(maximumAngleFromUpDegrees * math.pi / 180);
    if (verticalSlope > maximumSlope) {
      verticalSlope = maximumSlope;
      verticalBend = _fitBendWithFixedSlope(
        verticalValues,
        parameters,
        weights,
        verticalBase,
        verticalSlope,
      );
    }
    return QuadraticPath(
      base: Offset(horizontal[0], verticalBase),
      slope: Offset(horizontal[1], verticalSlope),
      bend: Offset(0, verticalBend),
    );
  }

  /// 기준값과 기울기를 고정한 최소제곱 휨 (0 이상)
  static double _fitBendWithFixedSlope(
    List<double> coordinates,
    List<double> parameters,
    List<double> weights,
    double base,
    double slope,
  ) {
    double numerator = 0;
    double denominator = 0;
    for (int index = 0; index < coordinates.length; index++) {
      final double square = parameters[index] * parameters[index];
      numerator +=
          weights[index] *
          (coordinates[index] - base - slope * parameters[index]) *
          square;
      denominator += weights[index] * square * square;
    }
    return denominator < 1e-12 ? 0 : math.max(0, numerator / denominator);
  }
}
