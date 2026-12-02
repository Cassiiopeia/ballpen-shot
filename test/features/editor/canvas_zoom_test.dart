import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/canvas_gesture_mode.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:flutter_test/flutter_test.dart';

const Size _viewportSize = Size(200, 400);

void main() {
  group('CanvasZoom', () {
    test('1배: 확대 아님, 위치 변환 그대로', () {
      expect(CanvasZoom.identity.isZoomed, isFalse);
      expect(
        CanvasZoom.identity.toCanvasPosition(const Offset(30, 40)),
        const Offset(30, 40),
      );
    });

    test('뷰포트 위치 <-> 캔버스 위치 왕복', () {
      const CanvasZoom zoom = CanvasZoom(
        scale: 2,
        translation: Offset(-50, -120),
      );
      expect(zoom.toCanvasPosition(const Offset(30, 40)), const Offset(40, 80));
      expect(
        zoom.toViewportPosition(const Offset(40, 80)),
        const Offset(30, 40),
      );
    });

    test('초점 기준 확대: 초점 아래 캔버스 위치 유지', () {
      const Offset focalPoint = Offset(100, 200);
      final CanvasZoom zoom = CanvasZoom.identity.transformedBy(
        focalPoint: focalPoint,
        scaleFactor: 2,
        focalPointDelta: Offset.zero,
        viewportSize: _viewportSize,
      );
      expect(zoom.scale, 2);
      expect(zoom.toCanvasPosition(focalPoint), focalPoint);
    });

    test('배율은 1..5로 제한', () {
      CanvasZoom transform(CanvasZoom zoom, double scaleFactor) {
        return zoom.transformedBy(
          focalPoint: const Offset(100, 200),
          scaleFactor: scaleFactor,
          focalPointDelta: Offset.zero,
          viewportSize: _viewportSize,
        );
      }

      expect(
        transform(CanvasZoom.identity, 100).scale,
        CanvasZoom.maximumScale,
      );
      expect(transform(CanvasZoom.identity, 0.1), CanvasZoom.identity);
    });

    test('1배에서는 이동해도 그대로', () {
      final CanvasZoom zoom = CanvasZoom.identity.transformedBy(
        focalPoint: const Offset(100, 200),
        scaleFactor: 1,
        focalPointDelta: const Offset(40, -30),
        viewportSize: _viewportSize,
      );
      expect(zoom, CanvasZoom.identity);
    });

    test('확대 상태 이동: 손가락만큼 이동, 가장자리 여유는 뷰포트 절반까지', () {
      const CanvasZoom zoomed = CanvasZoom(
        scale: 2,
        translation: Offset(-100, -200),
      );
      CanvasZoom pan(Offset delta) {
        return zoomed.transformedBy(
          focalPoint: const Offset(100, 200) + delta,
          scaleFactor: 1,
          focalPointDelta: delta,
          viewportSize: _viewportSize,
        );
      }

      expect(pan(const Offset(30, -20)).translation, const Offset(-70, -220));
      // 오른쪽으로 끝까지: 영상 왼쪽 가장자리가 뷰포트 가운데
      expect(pan(const Offset(1000, 0)).translation.dx, 100);
      // 왼쪽으로 끝까지: 영상 오른쪽 가장자리가 뷰포트 가운데
      expect(pan(const Offset(-1000, 0)).translation.dx, -300);
    });

    test('손을 뗀 뒤: 거의 1배면 원래 크기, 아니면 유지', () {
      const CanvasZoom nearlyOriginal = CanvasZoom(
        scale: 1.02,
        translation: Offset(-2, -3),
      );
      const CanvasZoom zoomed = CanvasZoom(scale: 1.5);
      expect(nearlyOriginal.settled(), CanvasZoom.identity);
      expect(zoomed.settled(), zoomed);
    });

    test('보간: 양 끝은 정확히 begin, end', () {
      const CanvasZoom zoomed = CanvasZoom(
        scale: 3,
        translation: Offset(-80, -40),
      );
      expect(CanvasZoom.lerp(zoomed, CanvasZoom.identity, 0), zoomed);
      expect(
        CanvasZoom.lerp(zoomed, CanvasZoom.identity, 1),
        CanvasZoom.identity,
      );
      expect(CanvasZoom.lerp(zoomed, CanvasZoom.identity, 0.5).scale, 2);
    });
  });

  group('CanvasGestureMode.resolve', () {
    CanvasGestureMode resolve({
      required int pointerCount,
      required bool hasPressedPoint,
      required bool isZoomed,
    }) {
      return CanvasGestureMode.resolve(
        pointerCount: pointerCount,
        hasPressedPoint: hasPressedPoint,
        isZoomed: isZoomed,
      );
    }

    test('두 손가락은 항상 확대·이동', () {
      expect(
        resolve(pointerCount: 2, hasPressedPoint: true, isZoomed: false),
        CanvasGestureMode.transformCanvas,
      );
    });

    test('손잡이 위 한 손가락은 확대 상태에서도 점 이동', () {
      for (final bool isZoomed in <bool>[false, true]) {
        expect(
          resolve(pointerCount: 1, hasPressedPoint: true, isZoomed: isZoomed),
          CanvasGestureMode.movePoint,
        );
      }
    });

    test('빈 곳 한 손가락: 확대 상태면 영상 이동, 1배면 없음', () {
      expect(
        resolve(pointerCount: 1, hasPressedPoint: false, isZoomed: true),
        CanvasGestureMode.transformCanvas,
      );
      expect(
        resolve(pointerCount: 1, hasPressedPoint: false, isZoomed: false),
        CanvasGestureMode.none,
      );
    });
  });
}
