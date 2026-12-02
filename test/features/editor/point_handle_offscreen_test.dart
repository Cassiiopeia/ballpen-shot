import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

void main() {
  test('화면 밖 점은 손잡이로 잡히지 않음 (#84)', () {
    const Size canvasSize = Size(100, 100);
    final List<TrajectoryPoint> points = <TrajectoryPoint>[
      const TrajectoryPoint(time: Duration.zero, position: Offset(0.5, -0.02)),
      const TrajectoryPoint(
        time: Duration(seconds: 1),
        position: Offset(0.5, 0.5),
      ),
    ];
    expect(
      PointHandleGeometry.isInsideFrame(const Offset(0.5, -0.02)),
      isFalse,
    );
    expect(
      PointHandleGeometry.findNearestPointIndex(
        points: points,
        canvasPosition: const Offset(50, 1),
        canvasSize: canvasSize,
        hitRadius: 20,
      ),
      isNull,
    );
    expect(
      PointHandleGeometry.findNearestPointIndex(
        points: points,
        canvasPosition: const Offset(50, 50),
        canvasSize: canvasSize,
        hitRadius: 20,
      ),
      1,
    );
  });
}
