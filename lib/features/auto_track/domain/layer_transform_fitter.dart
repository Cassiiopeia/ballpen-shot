import 'dart:math' as math;

import 'camera_motion_settings.dart';
import 'plane_transform.dart';

/// 타일 하나의 측정: 중심(x, y)과 남은 이동(dx, dy)
typedef TileShift = ({double x, double y, double dx, double dy});

/// 타일 이동 > 변환 재가중 최소제곱: 먼 배경은 닮음변환, 지면은 원근변환
/// 골퍼·클럽처럼 어긋난 타일은 잔차가 커서 가중치가 줄어듦
abstract final class LayerTransformFitter {
  /// 타일이 모자라면 null
  static PlaneTransform? fit(List<TileShift> shifts, {required bool isPlane}) {
    if (shifts.length < CameraMotionSettings.minimumFitTiles) return null;
    final bool isPerspectiveFit =
        isPlane && shifts.length >= CameraMotionSettings.minimumPlaneTiles;
    // 좌표 정규화 (연립방정식 조건 개선)
    final double centerX = _mean(shifts.map((TileShift s) => s.x));
    final double centerY = _mean(shifts.map((TileShift s) => s.y));
    final double spread = math.max(
      1,
      _deviation(shifts.map((TileShift s) => s.x), centerX) +
          _deviation(shifts.map((TileShift s) => s.y), centerY),
    );
    final List<({double x, double y, double u, double v})> pairs =
        <({double x, double y, double u, double v})>[
          for (final TileShift s in shifts)
            (
              x: (s.x - centerX) / spread,
              y: (s.y - centerY) / spread,
              u: (s.x + s.dx - centerX) / spread,
              v: (s.y + s.dy - centerY) / spread,
            ),
        ];
    final List<double> weights = List<double>.filled(pairs.length, 1);
    PlaneTransform normalized = PlaneTransform.identity;
    for (int round = 0; round < CameraMotionSettings.reweightRounds; round++) {
      final List<double>? parameters = _solve(pairs, weights, isPerspectiveFit);
      if (parameters == null) return null;
      normalized = _toTransform(parameters, isPerspectiveFit);
      for (final (int index, ({double x, double y, double u, double v}) pair)
          in pairs.indexed) {
        final ({double x, double y}) moved = normalized.apply(pair.x, pair.y);
        final double error =
            math.sqrt(
              math.pow(moved.x - pair.u, 2) + math.pow(moved.y - pair.v, 2),
            ) *
            spread;
        final double ratio =
            CameraMotionSettings.robustResidualPixels / math.max(error, 1e-6);
        weights[index] = math.min(1, ratio * ratio);
      }
    }
    final PlaneTransform normalize = PlaneTransform(<double>[
      1 / spread,
      0,
      -centerX / spread,
      0,
      1 / spread,
      -centerY / spread,
      0,
      0,
      1,
    ]);
    return normalize.inverted.after(normalized).after(normalize);
  }

  static PlaneTransform _toTransform(List<double> p, bool isPerspectiveFit) =>
      isPerspectiveFit
      ? PlaneTransform(<double>[...p, 1])
      : PlaneTransform(<double>[p[0], -p[1], p[2], p[1], p[0], p[3], 0, 0, 1]);

  /// 정규방정식 누적 > 가우스 소거. 원근 항은 0 쪽으로 약하게 당김
  static List<double>? _solve(
    List<({double x, double y, double u, double v})> pairs,
    List<double> weights,
    bool isPerspectiveFit,
  ) {
    final int size = isPerspectiveFit ? 8 : 4;
    final List<List<double>> normal = <List<double>>[
      for (int row = 0; row < size; row++) List<double>.filled(size + 1, 0),
    ];
    void accumulate(List<double> row, double target, double weight) {
      for (int i = 0; i < size; i++) {
        for (int j = 0; j < size; j++) {
          normal[i][j] += weight * row[i] * row[j];
        }
        normal[i][size] += weight * row[i] * target;
      }
    }

    for (final (int index, ({double x, double y, double u, double v}) p)
        in pairs.indexed) {
      final double weight = weights[index];
      if (isPerspectiveFit) {
        accumulate(
          <double>[p.x, p.y, 1, 0, 0, 0, -p.x * p.u, -p.y * p.u],
          p.u,
          weight,
        );
        accumulate(
          <double>[0, 0, 0, p.x, p.y, 1, -p.x * p.v, -p.y * p.v],
          p.v,
          weight,
        );
      } else {
        // u = a x - b y + tx, v = b x + a y + ty
        accumulate(<double>[p.x, -p.y, 1, 0], p.u, weight);
        accumulate(<double>[p.y, p.x, 0, 1], p.v, weight);
      }
    }
    if (isPerspectiveFit) {
      const double prior =
          CameraMotionSettings.perspectivePrior *
          CameraMotionSettings.perspectivePrior;
      normal[6][6] += prior;
      normal[7][7] += prior;
    }
    return _eliminate(normal);
  }

  static List<double>? _eliminate(List<List<double>> rows) {
    final int size = rows.length;
    for (int column = 0; column < size; column++) {
      int pivot = column;
      for (int row = column + 1; row < size; row++) {
        if (rows[row][column].abs() > rows[pivot][column].abs()) pivot = row;
      }
      if (rows[pivot][column].abs() < 1e-12) return null;
      final List<double> swapped = rows[column];
      rows[column] = rows[pivot];
      rows[pivot] = swapped;
      for (int row = 0; row < size; row++) {
        if (row == column) continue;
        final double factor = rows[row][column] / rows[column][column];
        for (int k = column; k <= size; k++) {
          rows[row][k] -= factor * rows[column][k];
        }
      }
    }
    return <double>[
      for (int row = 0; row < size; row++) rows[row][size] / rows[row][row],
    ];
  }

  static double _mean(Iterable<double> samples) =>
      samples.reduce((double a, double b) => a + b) / samples.length;

  static double _deviation(Iterable<double> samples, double mean) =>
      math.sqrt(_mean(samples.map((double s) => (s - mean) * (s - mean))));
}
