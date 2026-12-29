import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 저장 화면 비율: original 영상 그대로, 나머지는 가로 / 세로
enum ShotAspectRatio {
  original(null),
  portrait9x16(9 / 16),
  square(1),
  portrait4x5(4 / 5);

  const ShotAspectRatio(this.widthOverHeight);

  final double? widthOverHeight;
}

/// area: 좌우 반전까지 반영한 화면 방향 0..1, isLineCut: 선 일부가 영역 밖
typedef ShotFrameArea = ({Rect area, bool isLineCut});

/// 비율 > 잘라 남길 영역 (미리보기·겹침 배치·저장이 함께 씀)
/// 자동 자리: 선 전체를 가운데에 두되 공 출발점은 반드시 안에, 손으로 옮긴 중심이 있으면 그 자리
abstract final class ShotFrame {
  static const Rect fullArea = Rect.fromLTWH(0, 0, 1, 1);

  // 영상 비율과 이만큼 안으로 같으면 자르지 않음
  static const double _sameRatioTolerance = 0.01;
  // 출발점·선이 가장자리에 붙지 않게 두는 여유 (영상 폭·높이 비율)
  static const double _edgeMargin = 0.03;

  /// chosenCenter: 저장 좌표(반전 전) 기준 중심, null 이면 자동
  static ShotFrameArea of({
    required List<BallFlight> flights,
    required ShotAspectRatio aspectRatio,
    required Offset? chosenCenter,
    required double videoAspectRatio,
    required bool isMirrored,
  }) {
    final double? ratio = aspectRatio.widthOverHeight;
    if (ratio == null ||
        videoAspectRatio <= 0 ||
        (ratio / videoAspectRatio - 1).abs() < _sameRatioTolerance) {
      return (area: fullArea, isLineCut: false);
    }
    final double width = math.min(1, ratio / videoAspectRatio);
    final double height = math.min(1, videoAspectRatio / ratio);
    Offset toDisplay(Offset point) =>
        isMirrored ? Offset(1 - point.dx, point.dy) : point;
    final List<Offset> linePoints = <Offset>[
      for (final BallFlight flight in flights)
        if (flight.points.length >= 2)
          for (final Offset sample in flight.curveSamplesInFrameAt(
            flight.points.first.time,
          ))
            // 영상 밖으로 이어지는 선은 어차피 안 보여 가장자리로 봄
            toDisplay(
              Offset(sample.dx.clamp(0.0, 1.0), sample.dy.clamp(0.0, 1.0)),
            ),
    ];
    final List<Offset> tees = <Offset>[
      for (final BallFlight flight in flights)
        if (flight.points.isNotEmpty) toDisplay(flight.points.first.position),
    ];
    final Offset center = chosenCenter != null
        ? toDisplay(chosenCenter)
        : _automaticCenter(linePoints, tees, width, height);
    final Rect area = _placeAt(center, width, height);
    return (
      area: area,
      isLineCut: linePoints.any(
        (Offset point) => !area.inflate(_sameRatioTolerance).contains(point),
      ),
    );
  }

  /// 선을 감싸는 사각의 가운데 > 첫 출발점이 밖이면 안으로 끌어옴
  static Offset _automaticCenter(
    List<Offset> linePoints,
    List<Offset> tees,
    double width,
    double height,
  ) {
    final List<Offset> points = <Offset>[...linePoints, ...tees];
    if (points.isEmpty) return const Offset(0.5, 0.5);
    final double left = points.map((Offset p) => p.dx).reduce(math.min);
    final double right = points.map((Offset p) => p.dx).reduce(math.max);
    final double top = points.map((Offset p) => p.dy).reduce(math.min);
    final double bottom = points.map((Offset p) => p.dy).reduce(math.max);
    double x = (left + right) / 2;
    double y = (top + bottom) / 2;
    if (tees.isNotEmpty) {
      final double halfWidth = math.max(0, width / 2 - _edgeMargin);
      final double halfHeight = math.max(0, height / 2 - _edgeMargin);
      x = x.clamp(tees.first.dx - halfWidth, tees.first.dx + halfWidth);
      y = y.clamp(tees.first.dy - halfHeight, tees.first.dy + halfHeight);
    }
    return Offset(x, y);
  }

  static Rect _placeAt(Offset center, double width, double height) =>
      Rect.fromLTWH(
        (center.dx - width / 2).clamp(0.0, 1 - width),
        (center.dy - height / 2).clamp(0.0, 1 - height),
        width,
        height,
      );
}
