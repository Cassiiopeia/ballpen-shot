import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/canvas_gesture_mode.dart';
import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_loupe.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

const Size _viewportSize = Size(200, 400);
const CanvasZoom _doubleZoom = CanvasZoom(
  scale: 2,
  translation: Offset(-50, -120),
);

CanvasViewTransform _buildTransform({
  CanvasZoom zoom = CanvasZoom.identity,
  bool isMirrored = false,
}) {
  return CanvasViewTransform(
    viewportSize: _viewportSize,
    zoom: zoom,
    isMirrored: isMirrored,
  );
}

void main() {
  testRows('좌표 변환 표: 확대·이동·좌우 반전, 왕복, 손잡이·선 판정 반경', <String, void Function()>{
    '1배: 뷰포트 위치 > 정규화 좌표': () {
      expect(
        _buildTransform().toNormalizedPosition(const Offset(50, 100)),
        const Offset(0.25, 0.25),
      );
    },
    '2배 + 이동: 확대 전 위치로 되돌려 정규화': () {
      // (30 + 50) / 2 = 40 > 0.2, (40 + 120) / 2 = 80 > 0.2
      expect(
        _buildTransform(
          zoom: _doubleZoom,
        ).toNormalizedPosition(const Offset(30, 40)),
        const Offset(0.2, 0.2),
      );
    },
    '2배 + 이동 + 좌우 반전: 가로만 뒤집힘': () {
      expect(
        _buildTransform(
          zoom: _doubleZoom,
          isMirrored: true,
        ).toNormalizedPosition(const Offset(30, 40)),
        const Offset(0.8, 0.2),
      );
    },
    '정규화 좌표 <-> 뷰포트 위치 왕복 (확대·반전 조합 4개)': () {
      const Offset normalizedPosition = Offset(0.35, 0.6);
      for (final CanvasZoom zoom in <CanvasZoom>[
        CanvasZoom.identity,
        _doubleZoom,
      ]) {
        for (final bool isMirrored in <bool>[false, true]) {
          final CanvasViewTransform transform = _buildTransform(
            zoom: zoom,
            isMirrored: isMirrored,
          );
          final Offset roundTripPosition = transform.toNormalizedPosition(
            transform.toViewportPosition(normalizedPosition),
          );
          expect(roundTripPosition.dx, closeTo(normalizedPosition.dx, 1e-9));
          expect(roundTripPosition.dy, closeTo(normalizedPosition.dy, 1e-9));
        }
      }
    },
    '화면 밖으로 나간 위치는 0..1로 제한': () {
      expect(
        _buildTransform(
          zoom: _doubleZoom,
        ).toNormalizedPosition(const Offset(-500, 5000)),
        const Offset(0, 1),
      );
    },
    '착지 손잡이(#312): 영상 밖 착지만 보이는 영역 안으로, 다른 점과 보이는 착지는 그대로': () {
      const List<TrajectoryPoint> points = <TrajectoryPoint>[
        TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.5)),
        TrajectoryPoint(time: Duration(seconds: 1), position: Offset(1.3, 1.4)),
      ];
      final List<TrajectoryPoint> handlePoints = _buildTransform()
          .toHandlePoints(points, landingIndex: 1, edgeMarginPixels: 20);
      // 뷰포트 200x400, 여백 20 > 착지 (180, 380)
      final Offset landing = handlePoints.last.position;
      expect(landing.dx, closeTo(0.9, 1e-9));
      expect(landing.dy, closeTo(0.95, 1e-9));
      expect(handlePoints.first, points.first);
      const List<TrajectoryPoint> visiblePoints = <TrajectoryPoint>[
        TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.5)),
      ];
      expect(
        _buildTransform().toHandlePoints(
          visiblePoints,
          landingIndex: 0,
          edgeMarginPixels: 20,
        ),
        same(visiblePoints),
      );
    },
    '두 번 탭: 원래 크기 <-> 누른 곳 2배, 뷰포트가 줄면 이동도 같은 비율': () {
      const Offset focalPoint = Offset(100, 100);
      final CanvasZoom zoomed = CanvasZoom.identity.toggledAt(
        focalPoint,
        const Size(200, 400),
      );
      expect(zoomed.scale, CanvasZoom.doubleTapScale);
      expect(zoomed.toViewportPosition(focalPoint), focalPoint);
      expect(
        zoomed.toggledAt(focalPoint, const Size(200, 400)),
        CanvasZoom.identity,
      );
      expect(zoomed.resizedBy(0.5).translation, zoomed.translation * 0.5);
    },
    '빈 곳 한 손가락 끌기: 확대면 이동, 아니면 프레임 넘기기 (두 손가락 뒤 남은 손가락은 없음)': () {
      CanvasGestureMode resolve({
        bool isZoomed = false,
        bool hasUsedMultiplePointers = false,
      }) => CanvasGestureMode.resolve(
        pointerCount: 1,
        hasPressedPoint: false,
        isZoomed: isZoomed,
        hasUsedMultiplePointers: hasUsedMultiplePointers,
      );
      expect(resolve(), CanvasGestureMode.scrubFrames);
      expect(resolve(isZoomed: true), CanvasGestureMode.transformCanvas);
      expect(resolve(hasUsedMultiplePointers: true), CanvasGestureMode.none);
    },
    '손잡이 판정(#379): 확대로 뷰포트 밖에 중심이 있는 점은 가장자리 탭에서도 선택 안 됨': () {
      // 2배 + 이동 > 점 중심 (-10, 280)은 뷰포트 밖, 탭 (5, 280)과는 반경 22 안
      const List<TrajectoryPoint> points = <TrajectoryPoint>[
        TrajectoryPoint(time: Duration.zero, position: Offset(0.1, 0.5)),
      ];
      expect(
        _buildTransform(zoom: _doubleZoom).findNearestPointIndex(
          points: points,
          viewportPosition: const Offset(5, 280),
          hitRadius: 22,
        ),
        isNull,
      );
    },
    '손잡이 판정 반경은 확대해도 화면 거리 기준': () {
      const List<TrajectoryPoint> points = <TrajectoryPoint>[
        TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.5)),
      ];
      for (final bool isMirrored in <bool>[false, true]) {
        final CanvasViewTransform transform = _buildTransform(
          zoom: _doubleZoom,
          isMirrored: isMirrored,
        );
        final Offset handlePosition = transform.toViewportPosition(
          points.single.position,
        );
        int? findAt(Offset offsetFromHandle) {
          return transform.findNearestPointIndex(
            points: points,
            viewportPosition: handlePosition + offsetFromHandle,
            hitRadius: 22,
          );
        }

        expect(findAt(const Offset(20, 0)), 0);
        // 화면 30은 캔버스 15지만 판정은 화면 거리 22 기준
        expect(findAt(const Offset(30, 0)), isNull);
      }
    },
    '선 판정 반경은 확대·반전해도 화면 거리 24 기준, 겹치면 가장 가까운 타구': () {
      // 가로로 나란한 두 직선 타구 (정규화 y 0.5, 0.6)
      final List<BallFlight> flights = <BallFlight>[
        _buildLineFlight(0.5),
        _buildLineFlight(0.6),
      ];
      for (final CanvasZoom zoom in <CanvasZoom>[
        CanvasZoom.identity,
        _doubleZoom,
      ]) {
        for (final bool isMirrored in <bool>[false, true]) {
          final CanvasViewTransform transform = _buildTransform(
            zoom: zoom,
            isMirrored: isMirrored,
          );
          final Offset lineCenter = transform.toViewportPosition(
            const Offset(0.5, 0.5),
          );
          int? findAt(Offset offsetFromLine, {double radius = 24}) {
            return transform.findNearestFlightIndex(
              flights: flights,
              viewportPosition: lineCenter + offsetFromLine,
              hitRadius: radius,
              displayTime: Duration.zero,
            );
          }

          expect(findAt(const Offset(0, 20)), 0);
          // 화면 거리 30은 반경 밖 (확대하면 캔버스 거리는 줄지만 판정은 화면 기준)
          expect(findAt(const Offset(0, -30)), isNull);
          expect(findAt(const Offset(0, -30), radius: 31), 0);
        }
      }
    },
    '선 판정: 두 선이 모두 반경 안이면 더 가까운 선, 점 없는 타구는 건너뜀': () {
      final CanvasViewTransform transform = _buildTransform();
      final List<BallFlight> flights = <BallFlight>[
        BallFlight(),
        _buildLineFlight(0.5),
        _buildLineFlight(0.55),
      ];
      // y 0.5는 200, 0.55는 220: 215에서는 두 선 모두 24 안, 0.55 쪽이 더 가까움
      expect(
        transform.findNearestFlightIndex(
          flights: flights,
          viewportPosition: const Offset(100, 215),
          hitRadius: 24,
          displayTime: Duration.zero,
        ),
        2,
      );
      expect(
        transform.findNearestFlightIndex(
          flights: flights,
          viewportPosition: const Offset(100, 205),
          hitRadius: 24,
          displayTime: Duration.zero,
        ),
        1,
      );
    },
    '확대경 자리(#362): 위쪽 손가락 반대편, 가리지 않으면 유지, 위가 막히면 아래': () {
      const Size viewportSize = Size(300, 500);
      Offset resolveAt(Offset focalPoint, [Offset? previousCenter]) =>
          BsLoupe.resolveCenter(
            viewportSize: viewportSize,
            focalPoint: focalPoint,
            previousCenter: previousCenter,
          );
      // 지름 132 (짧은 변의 48% = 144 보다 작음), 모서리에서 8
      expect(BsLoupe.resolveDiameter(viewportSize), 132);
      expect(resolveAt(const Offset(60, 300)), const Offset(226, 74));
      expect(resolveAt(const Offset(240, 300)), const Offset(74, 74));
      // 같은 편으로 넘어와도 확대경과 떨어져 있으면 그대로
      expect(
        resolveAt(const Offset(240, 300), const Offset(226, 74)),
        const Offset(226, 74),
      );
      // 위 가운데: 두 위 모서리가 손가락에 닿아 아래 반대편
      expect(resolveAt(const Offset(150, 60)), const Offset(74, 426));
    },
  });
}

/// 정규화 y 높이의 가로 직선 타구 (점 2개)
BallFlight _buildLineFlight(double normalizedY) => BallFlight(
  points: <TrajectoryPoint>[
    TrajectoryPoint(time: Duration.zero, position: Offset(0.1, normalizedY)),
    TrajectoryPoint(
      time: const Duration(seconds: 1),
      position: Offset(0.9, normalizedY),
    ),
  ],
);
