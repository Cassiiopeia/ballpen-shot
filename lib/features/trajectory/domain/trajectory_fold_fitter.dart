import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/quadratic_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_shape_fitter.dart';
import 'package:ballpen_shot/features/trajectory/domain/weighted_polynomial_fit.dart';

/// 접힌 궤적 피팅: 정점 뒤 올라간 선을 따라 내려오는 점 > 점 사이 거리 누적 매개변수로 한 번에 최소제곱 (재투영 없음)
/// 곧게 위로 쏜 샷은 하강 점이 올라간 쪽에 붙어 호 길이 기준 재투영 피팅이 하강을 자르므로 따로 맞춤 (#84)
abstract final class TrajectoryFoldFitter {
  // 정점이 있다고 볼 최소 오르내림 (정규화 좌표): 정점이 처음·끝 점보다 이만큼 위
  static const double minimumApexRise = 0.05;
  // 이 피팅을 쓰는 최대 점 오차 (정규화 좌표): 넘으면 이상 점이 섞인 것으로 보고 기존 피팅으로
  static const double maximumResidual = 0.08;
  // 매개변수 다듬기: 반복 횟수, 점마다 옮길 수 있는 범위(전체 길이 비율), 범위 안 탐색 칸 수
  static const int refinementCount = 4;
  static const double slideWindow = 0.08;
  static const int slideStepCount = 80;

  /// 위로 올랐다가 정점 뒤 내려오는 점인지 (정점이 처음·끝이 아니고 양쪽보다 minimumApexRise 이상 위)
  static bool hasDescentAfterApex(List<Offset> positions) {
    if (positions.length < 4) return false;
    int apexIndex = 0;
    for (int index = 1; index < positions.length; index++) {
      if (positions[index].dy < positions[apexIndex].dy) apexIndex = index;
    }
    if (apexIndex == 0 || apexIndex == positions.length - 1) return false;
    final double apexHeight = positions[apexIndex].dy;
    return positions.first.dy - apexHeight >= minimumApexRise &&
        positions.last.dy - apexHeight >= minimumApexRise;
  }

  /// 시간순 점 > 곡선, 공답지 않거나 오차가 maximumResidual을 넘으면 null (호출한 쪽이 기존 피팅 사용)
  /// 거리 누적 매개변수로 맞춘 뒤, 점마다 곡선 위 이웃 위치로만 옮기며 다듬음 (올라간 쪽 가지로 넘어가지 않게)
  static TrajectoryShapeFit? fit(List<Offset> positions) {
    final List<double> weights = <double>[
      for (int index = 0; index < positions.length; index++)
        index == 0 ? TrajectoryShapeFitter.firstPointWeight : 1,
    ];
    List<double> parameters = _chordParameters(positions);
    QuadraticPath? path = _fitPath(positions, parameters, weights);
    for (int round = 0; path != null && round < refinementCount; round++) {
      parameters = _slideParameters(path, positions, parameters);
      path = _fitPath(positions, parameters, weights) ?? path;
    }
    if (path == null) return null;
    double squaredSum = 0;
    double maximumPointResidual = 0;
    for (int index = 0; index < positions.length; index++) {
      final double residual =
          (path.positionAt(parameters[index]) - positions[index]).distance;
      squaredSum += residual * residual;
      maximumPointResidual = math.max(maximumPointResidual, residual);
    }
    if (maximumPointResidual > maximumResidual) return null;
    return TrajectoryShapeFit(
      path: path,
      startParameter: parameters.first,
      endParameter: parameters.last,
      keptIndexes: List<int>.generate(positions.length, (int index) => index),
      keptParameters: parameters,
      droppedIndexes: const <int>[],
      rootMeanSquareResidual: math.sqrt(squaredSum / positions.length),
      maximumResidual: maximumPointResidual,
    );
  }

  /// 매개변수 > 최소제곱 곡선 (좌우가 되돌아가면 직선으로, 공답지 않으면 null)
  static QuadraticPath? _fitPath(
    List<Offset> positions,
    List<double> parameters,
    List<double> weights,
  ) {
    final List<double>? horizontal = WeightedPolynomialFit.fitQuadratic(
      <double>[for (final Offset position in positions) position.dx],
      parameters,
      weights,
    );
    final List<double>? vertical = WeightedPolynomialFit.fitQuadratic(
      <double>[for (final Offset position in positions) position.dy],
      parameters,
      weights,
    );
    if (horizontal == null || vertical == null) return null;
    final QuadraticPath quadraticPath = QuadraticPath(
      base: Offset(horizontal[0], vertical[0]),
      slope: Offset(horizontal[1], vertical[1]),
      bend: Offset(horizontal[2], vertical[2]),
    );
    return quadraticPath.hasPhysicalShape(parameters.first, parameters.last)
        ? quadraticPath
        : _withStraightHorizontal(
            quadraticPath,
            positions,
            parameters,
            weights,
          );
  }

  /// 점마다 현재 위치 앞뒤 slideWindow 안에서 곡선에 가장 가까운 매개변수로 (앞 점보다 뒤)
  static List<double> _slideParameters(
    QuadraticPath path,
    List<Offset> positions,
    List<double> parameters,
  ) {
    final List<double> slid = <double>[];
    for (int index = 0; index < positions.length; index++) {
      final double lowest = index == 0
          ? parameters[index] - slideWindow
          : math.max(slid.last, parameters[index] - slideWindow);
      final double highest = math.max(lowest, parameters[index] + slideWindow);
      double bestParameter = lowest;
      double bestDistance = double.infinity;
      for (int step = 0; step <= slideStepCount; step++) {
        final double candidate =
            lowest + (highest - lowest) * step / slideStepCount;
        final double distance =
            (path.positionAt(candidate) - positions[index]).distanceSquared;
        if (distance < bestDistance) {
          bestDistance = distance;
          bestParameter = candidate;
        }
      }
      slid.add(bestParameter);
    }
    return slid;
  }

  /// 좌우가 되돌아가는 피팅 > 좌우를 직선(등속)으로 바꾼 곡선, 그래도 공답지 않으면 null
  static QuadraticPath? _withStraightHorizontal(
    QuadraticPath path,
    List<Offset> positions,
    List<double> parameters,
    List<double> weights,
  ) {
    final List<double>? line = WeightedPolynomialFit.fitLine(
      <double>[for (final Offset position in positions) position.dx],
      parameters,
      weights,
    );
    if (line == null) return null;
    final QuadraticPath straightened = QuadraticPath(
      base: Offset(line[0], path.base.dy),
      slope: Offset(line[1], path.slope.dy),
      bend: Offset(0, path.bend.dy),
    );
    return straightened.hasPhysicalShape(parameters.first, parameters.last)
        ? straightened
        : null;
  }

  /// 점 사이 거리 누적 비율 (0..1)
  static List<double> _chordParameters(List<Offset> positions) {
    final List<double> cumulative = <double>[0];
    for (int index = 1; index < positions.length; index++) {
      cumulative.add(
        cumulative.last + (positions[index] - positions[index - 1]).distance,
      );
    }
    final double total = cumulative.last;
    return <double>[for (final double length in cumulative) length / total];
  }
}
