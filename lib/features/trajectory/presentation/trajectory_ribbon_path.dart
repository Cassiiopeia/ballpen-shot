import 'dart:math' as math;
import 'dart:ui';

/// 띠 끝 모양: round 반원, square 반폭만큼 늘린 평평한 끝(형광펜), butt 잘린 끝(색 구간 경계)
enum TrajectoryRibbonCap { round, square, butt }

/// 가변 폭 띠: 중심점·폭 목록 > 외곽선 Path 하나 (선분 조각 겹치기 없음 > 이음새·계단 없음)
/// 법선은 앞뒤 점 방향 평균, 양 끝 방향은 일정 거리 뒤 점 기준 (머리가 표본 바로 뒤여도 끝 모양이 흔들리지 않음)
/// 안쪽 가장자리가 접히는 급커브 점은 foldPoints로 알려 호출부가 원으로 메움
class TrajectoryRibbonPath {
  // 같은 점으로 보는 거리 (논리 픽셀): 너무 가까운 점은 방향이 흔들림
  static const double _duplicatePointDistancePixels = 0.35;

  // 끝 방향을 잴 때 거슬러 갈 최소 거리 (논리 픽셀, 반폭과 이 값 중 큰 값)
  static const double _endDirectionMinimumDistancePixels = 2;

  // 반원 끝 분할 수: 반지름 1px당 1, 최소·최대
  static const int _minimumCapSegmentCount = 6;
  static const int _maximumCapSegmentCount = 24;

  final Path path = Path()..fillType = PathFillType.nonZero;

  // 안쪽 가장자리가 뒤집힌 점 (중심, 폭): 호출부가 원으로 메움
  final List<(Offset, double)> foldPoints = <(Offset, double)>[];

  final List<Offset> _centers = <Offset>[];
  final List<double> _widths = <double>[];
  final List<Offset> _normals = <Offset>[];

  /// 중심점·폭 > 외곽선 Path (path 버퍼 재사용, 점이 1개면 끝 모양 하나)
  Path build({
    required List<Offset> centers,
    required List<double> widths,
    required TrajectoryRibbonCap startCap,
    required TrajectoryRibbonCap endCap,
  }) {
    path.reset();
    foldPoints.clear();
    _collectDistinctPoints(centers, widths);
    if (_centers.length < 2) {
      _addDot(_centers.first, _widths.first, startCap);
      return path;
    }
    _resolveNormals();
    _addOutline(startCap, endCap);
    _collectFoldPoints();
    return path;
  }

  /// 가까운 점 합치기 (마지막 점은 항상 유지: 머리 위치가 정확해야 함)
  void _collectDistinctPoints(List<Offset> centers, List<double> widths) {
    _centers.clear();
    _widths.clear();
    for (var index = 0; index < centers.length; index++) {
      final isClose =
          _centers.isNotEmpty &&
          (centers[index] - _centers.last).distance <
              _duplicatePointDistancePixels;
      if (!isClose) {
        _centers.add(centers[index]);
        _widths.add(widths[index]);
      } else if (index == centers.length - 1) {
        _centers.last = centers[index];
        _widths.last = widths[index];
      }
    }
  }

  /// 점별 왼쪽 법선: 안쪽 점은 앞뒤 점 방향, 양 끝은 일정 거리 뒤 점 방향
  void _resolveNormals() {
    _normals.clear();
    final lastIndex = _centers.length - 1;
    for (var index = 0; index <= lastIndex; index++) {
      final Offset direction;
      if (index == 0) {
        direction = _endDirection(fromIndex: 0, step: 1);
      } else if (index == lastIndex) {
        direction = _endDirection(fromIndex: lastIndex, step: -1);
      } else {
        direction = _unit(_centers[index + 1] - _centers[index - 1]);
      }
      _normals.add(Offset(-direction.dy, direction.dx));
    }
  }

  /// 끝점 진행 방향 (끝 > 바깥): 반폭 이상 떨어진 점까지 거슬러 잼
  Offset _endDirection({required int fromIndex, required int step}) {
    final endPoint = _centers[fromIndex];
    final minimumDistance = math.max(
      _endDirectionMinimumDistancePixels,
      _widths[fromIndex] / 2,
    );
    var otherIndex = fromIndex + step;
    while (otherIndex + step >= 0 &&
        otherIndex + step < _centers.length &&
        (_centers[otherIndex] - endPoint).distance < minimumDistance) {
      otherIndex += step;
    }
    final towardEnd = endPoint - _centers[otherIndex];
    // step 1(출발 끝)은 진행 방향이 바깥의 반대
    return _unit(step > 0 ? -towardEnd : towardEnd);
  }

  /// 왼쪽 가장자리(앞으로) > 머리 끝 > 오른쪽 가장자리(뒤로) > 꼬리 끝
  void _addOutline(TrajectoryRibbonCap startCap, TrajectoryRibbonCap endCap) {
    final lastIndex = _centers.length - 1;
    final firstLeft = _centers[0] + _normals[0] * (_widths[0] / 2);
    path.moveTo(firstLeft.dx, firstLeft.dy);
    for (var index = 1; index <= lastIndex; index++) {
      _lineTo(_centers[index] + _normals[index] * (_widths[index] / 2));
    }
    _addCap(lastIndex, endCap, isHead: true);
    for (var index = lastIndex; index >= 0; index--) {
      _lineTo(_centers[index] - _normals[index] * (_widths[index] / 2));
    }
    _addCap(0, startCap, isHead: false);
    path.close();
  }

  /// 끝 모양: 머리는 왼쪽 > 오른쪽, 꼬리는 오른쪽 > 왼쪽으로 바깥(진행 방향 바깥)을 돌아감
  void _addCap(int index, TrajectoryRibbonCap cap, {required bool isHead}) {
    final center = _centers[index];
    final radius = _widths[index] / 2;
    final normal = _normals[index];
    // 바깥 방향: 머리는 진행 방향, 꼬리는 반대
    final outward = isHead
        ? Offset(normal.dy, -normal.dx)
        : Offset(-normal.dy, normal.dx);
    final startSide = isHead ? normal : -normal;
    switch (cap) {
      case TrajectoryRibbonCap.butt:
        return;
      case TrajectoryRibbonCap.square:
        _lineTo(center + (startSide + outward) * radius);
        _lineTo(center + (-startSide + outward) * radius);
        return;
      case TrajectoryRibbonCap.round:
        final segmentCount = radius.ceil().clamp(
          _minimumCapSegmentCount,
          _maximumCapSegmentCount,
        );
        for (var step = 1; step < segmentCount; step++) {
          final angle = math.pi * step / segmentCount;
          _lineTo(
            center +
                (startSide * math.cos(angle) + outward * math.sin(angle)) *
                    radius,
          );
        }
    }
  }

  /// 안쪽 가장자리가 진행 방향과 반대로 가는 선분 양 끝 (곡률 반경 < 반폭)
  void _collectFoldPoints() {
    for (var index = 1; index < _centers.length; index++) {
      final centerStep = _centers[index] - _centers[index - 1];
      for (final side in const <double>[1, -1]) {
        final previousEdge =
            _centers[index - 1] +
            _normals[index - 1] * (side * _widths[index - 1] / 2);
        final currentEdge =
            _centers[index] + _normals[index] * (side * _widths[index] / 2);
        final edgeStep = currentEdge - previousEdge;
        if (edgeStep.dx * centerStep.dx + edgeStep.dy * centerStep.dy <= 0) {
          foldPoints
            ..add((_centers[index - 1], _widths[index - 1]))
            ..add((_centers[index], _widths[index]));
          break;
        }
      }
    }
  }

  void _addDot(Offset center, double width, TrajectoryRibbonCap cap) {
    final radius = width / 2;
    if (cap == TrajectoryRibbonCap.round) {
      path.addOval(Rect.fromCircle(center: center, radius: radius));
    } else {
      path.addRect(Rect.fromCircle(center: center, radius: radius));
    }
  }

  void _lineTo(Offset point) => path.lineTo(point.dx, point.dy);

  static Offset _unit(Offset vector) {
    final length = vector.distance;
    return length == 0 ? const Offset(1, 0) : vector / length;
  }
}
