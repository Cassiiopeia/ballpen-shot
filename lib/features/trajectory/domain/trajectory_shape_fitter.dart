import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/physical_parabola_fitter.dart';
import 'package:ballpen_shot/features/trajectory/domain/quadratic_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/weighted_polynomial_fit.dart';

/// 피팅 결과: 곡선, 곡선 구간 [startParameter, endParameter], 남긴 점의 매개변수와 오차
class TrajectoryShapeFit {
  const TrajectoryShapeFit({
    required this.path,
    required this.startParameter,
    required this.endParameter,
    required this.keptIndexes,
    required this.keptParameters,
    required this.droppedIndexes,
    required this.rootMeanSquareResidual,
    required this.maximumResidual,
  });

  final QuadraticPath path;
  final double startParameter;
  final double endParameter;
  // 곡선 모양에 쓴 점 번호(입력 순서)와 그 점이 곡선 위에서 가진 매개변수 (비감소)
  final List<int> keptIndexes;
  final List<double> keptParameters;
  // 오차가 커서 뺀 점 번호
  final List<int> droppedIndexes;
  // 남긴 점과 곡선 사이 거리 (정규화 좌표)
  final double rootMeanSquareResidual;
  final double maximumResidual;
}

/// 궤적 모양 피팅: 점 > 하나의 2차 곡선 (가중 최소제곱, 곡선 위 재투영 반복)
/// 곡률 상한과 접힘 방지를 넘으면 휨을 줄이고, 오차가 큰 점은 하나씩 제외 (시작점은 항상 유지)
abstract final class TrajectoryShapeFitter {
  // 곡률 상한 (1/정규화 거리): 반지름 0.005 미만의 급커브 금지 (좁은 수직 비행의 정점은 허용)
  static const double maximumCurvature = 200;
  // 구간 안 최소 속력 / 평균 속력 하한: 이보다 작으면 되돌아오는 접힘으로 봄
  static const double minimumSpeedRatio = 0.15;
  // 이상 점 판정: 곡선까지 거리가 max(하한, 중앙값 배수)를 넘음 (정규화 좌표)
  static const double outlierDistanceFloor = 0.03;
  static const double outlierMedianMultiplier = 3;
  // 이상 점을 빼고도 곡선을 정하려면 남아야 하는 점 수, 뺄 수 있는 최대 비율
  static const int minimumPointCountForRejection = 5;
  static const double maximumDroppedFraction = 1 / 3;
  // 물리 포물선 대체 시 시작 접선이 위쪽에서 벗어날 수 있는 최대 각도 (도, 정규화 좌표)
  // auto_track의 LaunchDirectionPrior.maximumAngleFromUpDegrees와 같은 값
  static const double maximumLaunchAngleFromUpDegrees = 45;
  // 시작점(공 위치) 가중치: 곡선이 시작점 가까이 지나게
  static const double firstPointWeight = 3;
  // 제약 적용과 재투영을 되풀이하는 횟수
  static const int constraintRounds = 3;
  // 곡선 위 재투영으로 매개변수를 다듬는 횟수
  static const int refinementCount = 3;
  // 투영 탐색: 매개변수 범위(정규화 구간 양옆 여유), 거친 칸 수, 세밀화 반복
  static const double projectionMargin = 0.2;
  static const int projectionCoarseCount = 140;
  static const int projectionRefineCount = 70;
  // 같은 위치·같은 매개변수로 보는 값
  static const double _epsilon = 1e-9;

  /// positions: 시간순 위치 2개 이상. 이상 점 제외는 isOutlierRejectionEnabled일 때만
  static TrajectoryShapeFit fit(
    List<Offset> positions, {
    required bool isOutlierRejectionEnabled,
  }) {
    final List<int> keptIndexes = List<int>.generate(
      positions.length,
      (int index) => index,
    );
    final List<int> droppedIndexes = <int>[];
    final int maximumDroppedCount = (positions.length * maximumDroppedFraction)
        .floor();
    while (true) {
      final TrajectoryShapeFit result = _fitKept(
        positions,
        keptIndexes,
        droppedIndexes,
      );
      final int? worstIndex = isOutlierRejectionEnabled
          ? _findOutlierIndex(positions, result)
          : null;
      if (worstIndex == null ||
          droppedIndexes.length >= maximumDroppedCount ||
          keptIndexes.length < minimumPointCountForRejection) {
        return result;
      }
      keptIndexes.remove(worstIndex);
      droppedIndexes.add(worstIndex);
    }
  }

  /// 시작점을 뺀 점 중 이상 점 번호 (없으면 null)
  static int? _findOutlierIndex(
    List<Offset> positions,
    TrajectoryShapeFit result,
  ) {
    final List<double> residuals = <double>[
      for (int order = 0; order < result.keptIndexes.length; order++)
        (result.path.positionAt(result.keptParameters[order]) -
                positions[result.keptIndexes[order]])
            .distance,
    ];
    final List<double> sortedResiduals = List<double>.of(residuals)..sort();
    final double median = sortedResiduals[sortedResiduals.length ~/ 2];
    final double threshold = math.max(
      outlierDistanceFloor,
      outlierMedianMultiplier * median,
    );
    int? worstIndex;
    double worstResidual = threshold;
    for (int order = 1; order < residuals.length; order++) {
      if (residuals[order] > worstResidual) {
        worstResidual = residuals[order];
        worstIndex = result.keptIndexes[order];
      }
    }
    return worstIndex;
  }

  /// 남긴 점 > 곡선: 코드 길이 매개변수 > (최소제곱 > 재투영) 반복 > 제약 적용 > 최종 투영
  static TrajectoryShapeFit _fitKept(
    List<Offset> positions,
    List<int> keptIndexes,
    List<int> droppedIndexes,
  ) {
    final List<Offset> points = <Offset>[
      for (final int index in keptIndexes) positions[index],
    ];
    List<double> parameters = _chordParameters(points);
    QuadraticPath path = _solveLeastSquares(points, parameters);
    for (int round = 0; round < refinementCount; round++) {
      final List<double>? projected = _projectAllNormalized(path, points);
      if (projected == null) break;
      parameters = projected;
      path = _solveLeastSquares(points, parameters);
    }
    List<double> finalParameters = _projectAll(path, points);
    if (!path.hasPhysicalShape(finalParameters.first, finalParameters.last)) {
      // 정점 2개·좌우 반전 등 공답지 않은 모양 > 관측은 입력으로만 쓰고 물리 포물선으로 대체
      path = PhysicalParabolaFitter.fit(
        points: points,
        parameters: parameters,
        firstPointWeight: firstPointWeight,
        maximumAngleFromUpDegrees: maximumLaunchAngleFromUpDegrees,
      );
      finalParameters = _projectAll(path, points);
    }
    // 제약 적용 > 재투영 (구간이 바뀌므로 제약을 안정될 때까지 반복)
    for (int round = 0; round < constraintRounds; round++) {
      path = _constrain(path, finalParameters.first, finalParameters.last);
      finalParameters = _projectAll(path, points);
    }
    if (finalParameters.last - finalParameters.first < _epsilon) {
      // 한 점으로 접힘: 첫 점과 마지막 점을 잇는 직선
      parameters = _chordParameters(points);
      path = _lineThrough(points.first, points.last, 0, 1);
      finalParameters = parameters;
    }
    double squaredSum = 0;
    double maximumResidual = 0;
    for (int order = 0; order < points.length; order++) {
      final double residual =
          (path.positionAt(finalParameters[order]) - points[order]).distance;
      squaredSum += residual * residual;
      maximumResidual = math.max(maximumResidual, residual);
    }
    return TrajectoryShapeFit(
      path: path,
      startParameter: finalParameters.first,
      endParameter: finalParameters.last,
      keptIndexes: List<int>.of(keptIndexes),
      keptParameters: finalParameters,
      droppedIndexes: List<int>.of(droppedIndexes),
      rootMeanSquareResidual: math.sqrt(squaredSum / points.length),
      maximumResidual: maximumResidual,
    );
  }

  /// 누적 거리 비율 (0..1), 전부 같은 위치면 모두 0
  static List<double> _chordParameters(List<Offset> points) {
    final List<double> cumulative = <double>[0];
    for (int index = 1; index < points.length; index++) {
      cumulative.add(
        cumulative.last + (points[index] - points[index - 1]).distance,
      );
    }
    final double total = cumulative.last;
    if (total < _epsilon) return List<double>.filled(points.length, 0);
    return <double>[for (final double value in cumulative) value / total];
  }

  /// 가중 최소제곱 2차 곡선 (점 2개나 행렬이 특이하면 직선, 그래도 안 되면 정지)
  static QuadraticPath _solveLeastSquares(
    List<Offset> points,
    List<double> parameters,
  ) {
    if (points.length >= 3) {
      final QuadraticPath? quadratic = _solveQuadratic(points, parameters);
      if (quadratic != null) return quadratic;
    }
    final double span = parameters.last - parameters.first;
    if (span < _epsilon) {
      return QuadraticPath(
        base: points.first,
        slope: Offset.zero,
        bend: Offset.zero,
      );
    }
    return _lineThrough(
      points.first,
      points.last,
      parameters.first,
      parameters.last,
    );
  }

  static QuadraticPath? _solveQuadratic(
    List<Offset> points,
    List<double> parameters,
  ) {
    final List<double> weights = <double>[
      for (int index = 0; index < points.length; index++)
        index == 0 ? firstPointWeight : 1,
    ];
    final List<double>? horizontal = WeightedPolynomialFit.fitQuadratic(
      <double>[for (final Offset point in points) point.dx],
      parameters,
      weights,
    );
    final List<double>? vertical = WeightedPolynomialFit.fitQuadratic(
      <double>[for (final Offset point in points) point.dy],
      parameters,
      weights,
    );
    if (horizontal == null || vertical == null) return null;
    return QuadraticPath(
      base: Offset(horizontal[0], vertical[0]),
      slope: Offset(horizontal[1], vertical[1]),
      bend: Offset(horizontal[2], vertical[2]),
    );
  }

  /// 매개변수 startParameter에서 start, endParameter에서 end를 지나는 직선
  static QuadraticPath _lineThrough(
    Offset start,
    Offset end,
    double startParameter,
    double endParameter,
  ) {
    final Offset slope = (end - start) / (endParameter - startParameter);
    return QuadraticPath(
      base: start - slope * startParameter,
      slope: slope,
      bend: Offset.zero,
    );
  }

  /// 점들을 곡선에 투영 > 매개변수 (비감소로 보정). 0..1로 맞춘 값, 구간이 접히면 null
  static List<double>? _projectAllNormalized(
    QuadraticPath path,
    List<Offset> points,
  ) {
    final List<double> projected = _projectAll(path, points);
    final double span = projected.last - projected.first;
    if (span < _epsilon) return null;
    return <double>[
      for (final double value in projected) (value - projected.first) / span,
    ];
  }

  static List<double> _projectAll(QuadraticPath path, List<Offset> points) {
    final List<double> projected = <double>[];
    for (final Offset point in points) {
      final double parameter = _projectOne(path, point);
      projected.add(
        projected.isEmpty ? parameter : math.max(parameter, projected.last),
      );
    }
    return projected;
  }

  /// 점에서 곡선 위 가장 가까운 매개변수: 거친 탐색 > 이웃 구간 삼분 탐색
  static double _projectOne(QuadraticPath path, Offset point) {
    const double rangeStart = -projectionMargin;
    const double rangeLength = 1 + 2 * projectionMargin;
    const double step = rangeLength / projectionCoarseCount;
    double bestParameter = rangeStart;
    double bestDistance = double.infinity;
    for (int index = 0; index <= projectionCoarseCount; index++) {
      final double parameter = rangeStart + step * index;
      final double distance =
          (path.positionAt(parameter) - point).distanceSquared;
      if (distance < bestDistance) {
        bestDistance = distance;
        bestParameter = parameter;
      }
    }
    double low = bestParameter - step;
    double high = bestParameter + step;
    for (int round = 0; round < projectionRefineCount; round++) {
      final double firstThird = low + (high - low) / 3;
      final double secondThird = high - (high - low) / 3;
      if ((path.positionAt(firstThird) - point).distanceSquared <
          (path.positionAt(secondThird) - point).distanceSquared) {
        high = secondThird;
      } else {
        low = firstThird;
      }
    }
    return (low + high) / 2;
  }

  /// 곡률 상한·접힘 방지를 지키는 가장 큰 휨 (이분 탐색), 직선도 안 되면 양 끝 직선
  static QuadraticPath _constrain(
    QuadraticPath path,
    double startParameter,
    double endParameter,
  ) {
    bool isAcceptable(QuadraticPath candidate) =>
        candidate.hasPhysicalShape(startParameter, endParameter) &&
        candidate.maximumCurvature(startParameter, endParameter) <=
            maximumCurvature &&
        candidate.minimumSpeedRatio(startParameter, endParameter) >=
            minimumSpeedRatio;
    if (isAcceptable(path)) return path;
    final QuadraticPath straightened = path.withBendScaled(0);
    if (!isAcceptable(straightened)) {
      return _lineThrough(
        path.positionAt(startParameter),
        path.positionAt(endParameter),
        startParameter,
        endParameter,
      );
    }
    double acceptableFactor = 0;
    double rejectedFactor = 1;
    for (int round = 0; round < 20; round++) {
      final double middle = (acceptableFactor + rejectedFactor) / 2;
      if (isAcceptable(path.withBendScaled(middle))) {
        acceptableFactor = middle;
      } else {
        rejectedFactor = middle;
      }
    }
    return path.withBendScaled(acceptableFactor);
  }
}
