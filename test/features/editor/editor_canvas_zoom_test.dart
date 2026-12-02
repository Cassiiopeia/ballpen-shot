import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_canvas_gesture_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

const String _resetZoomLabel = '원래 크기';
const CanvasZoom _doubleZoom = CanvasZoom(
  scale: 2,
  translation: Offset(-60, -100),
);

ValueNotifier<CanvasZoom> _findCanvasZoom(WidgetTester tester) {
  return tester
      .widget<EditorVideoCanvas>(find.byType(EditorVideoCanvas))
      .canvasZoom;
}

Future<void> _applyZoom(WidgetTester tester, CanvasZoom zoom) async {
  _findCanvasZoom(tester).value = zoom;
  await tester.pumpAndSettle();
}

/// 화면 위치 > 화면에 그려진(확대·이동된) 영상 층 안 비율 위치
Offset _toRenderedLayerFraction(WidgetTester tester, Offset screenPosition) {
  final Rect layerRect = tester.getRect(find.byType(EditorPointHandleLayer));
  final Offset layerPosition = screenPosition - layerRect.topLeft;
  return Offset(
    layerPosition.dx / layerRect.width,
    layerPosition.dy / layerRect.height,
  );
}

/// 점의 정규화 좌표 > 화면에 그려진 손잡이 위치 (반전 없음)
Offset _findHandlePosition(WidgetTester tester, Offset normalizedPosition) {
  final Rect layerRect = tester.getRect(find.byType(EditorPointHandleLayer));
  return layerRect.topLeft +
      Offset(
        layerRect.width * normalizedPosition.dx,
        layerRect.height * normalizedPosition.dy,
      );
}

void main() {
  testWidgets('2배 확대 + 이동 후 빈 곳 탭 > 화면에 보이는 영상 위치의 정규화 좌표로 점 추가', (
    WidgetTester tester,
  ) async {
    await pumpEditorLayout(tester, screenSize: const Size(390, 844));
    await _applyZoom(tester, _doubleZoom);
    final Rect viewportRect = tester.getRect(
      find.byType(EditorCanvasGestureLayer),
    );
    final Rect layerRect = tester.getRect(find.byType(EditorPointHandleLayer));
    expect(layerRect.width, closeTo(viewportRect.width * 2, 0.01));
    expect(layerRect.topLeft, viewportRect.topLeft + _doubleZoom.translation);

    final Offset tapPosition = findViewportPosition(
      tester,
      const Offset(0.3, 0.6),
    );
    final Offset expectedPosition = _toRenderedLayerFraction(
      tester,
      tapPosition,
    );
    await tester.tapAt(tapPosition);
    await tester.pumpAndSettle();

    final Offset position = readEditorState(tester).points.single.position;
    expect(position.dx, closeTo(expectedPosition.dx, 0.001));
    expect(position.dy, closeTo(expectedPosition.dy, 0.001));
    // 1배였다면 (0.3, 0.6)
    expect(position.dx, isNot(closeTo(0.3, 0.05)));
  });

  testWidgets('2배 확대 + 이동 + 좌우 반전 탭 > 가로만 뒤집힌 좌표로 점 추가', (
    WidgetTester tester,
  ) async {
    await pumpEditorLayout(tester, screenSize: const Size(390, 844));
    readEditorContainer(tester).read(editorProvider.notifier).toggleMirror();
    await _applyZoom(tester, _doubleZoom);

    final Offset tapPosition = findViewportPosition(
      tester,
      const Offset(0.3, 0.6),
    );
    final Offset renderedFraction = _toRenderedLayerFraction(
      tester,
      tapPosition,
    );
    await tester.tapAt(tapPosition);
    await tester.pumpAndSettle();

    final Offset position = readEditorState(tester).points.single.position;
    expect(position.dx, closeTo(1 - renderedFraction.dx, 0.001));
    expect(position.dy, closeTo(renderedFraction.dy, 0.001));
  });

  testWidgets('확대 상태 손잡이 드래그 > 점만 이동(손가락 거리 = 화면 거리), 영상은 그대로', (
    WidgetTester tester,
  ) async {
    await pumpEditorLayout(tester, screenSize: const Size(390, 844));
    await tester.tapAt(findViewportPosition(tester, const Offset(0.4, 0.5)));
    await _applyZoom(tester, _doubleZoom);
    final Offset before = readEditorState(tester).points.single.position;
    final Rect layerRect = tester.getRect(find.byType(EditorPointHandleLayer));

    await tester.dragFrom(
      _findHandlePosition(tester, before),
      const Offset(0, 60),
    );
    await tester.pumpAndSettle();

    final Offset after = readEditorState(tester).points.single.position;
    expect(after.dx, closeTo(before.dx, 0.001));
    expect(after.dy, closeTo(before.dy + 60 / layerRect.height, 0.001));
    expect(_findCanvasZoom(tester).value, _doubleZoom);
    expect(readEditorState(tester).points, hasLength(1));
  });

  testWidgets('빈 곳 한 손가락 드래그: 확대 상태면 영상 이동, 1배면 아무 일 없음', (
    WidgetTester tester,
  ) async {
    await pumpEditorLayout(tester, screenSize: const Size(390, 844));
    final Offset emptyPosition = findViewportPosition(
      tester,
      const Offset(0.3, 0.6),
    );

    await tester.dragFrom(emptyPosition, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(_findCanvasZoom(tester).value, CanvasZoom.identity);

    await _applyZoom(tester, _doubleZoom);
    await tester.dragFrom(emptyPosition, const Offset(0, 60));
    await tester.pumpAndSettle();
    final CanvasZoom pannedZoom = _findCanvasZoom(tester).value;
    expect(pannedZoom.scale, 2);
    expect(pannedZoom.translation.dx, _doubleZoom.translation.dx);
    expect(pannedZoom.translation.dy, greaterThan(_doubleZoom.translation.dy));
    expect(readEditorState(tester).points, isEmpty);
  });

  testWidgets('두 손가락 벌리기 > 확대, 원래 크기 버튼 표시 > 누르면 1배 복귀 후 버튼 사라짐', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(
      tester,
      screenSize: const Size(390, 844),
    );
    expect(find.bySemanticsLabel(_resetZoomLabel), findsNothing);

    final Offset center = findViewportPosition(tester, const Offset(0.4, 0.5));
    final TestGesture firstFinger = await tester.startGesture(
      center - const Offset(30, 0),
    );
    final TestGesture secondFinger = await tester.startGesture(
      center + const Offset(30, 0),
    );
    for (int step = 0; step < 4; step++) {
      await firstFinger.moveBy(const Offset(-20, 0));
      await secondFinger.moveBy(const Offset(20, 0));
      await tester.pump();
    }
    await firstFinger.up();
    await secondFinger.up();
    await tester.pumpAndSettle();

    final double zoomedScale = _findCanvasZoom(tester).value.scale;
    expect(zoomedScale, greaterThan(1.5));
    expect(readEditorState(tester).points, isEmpty);
    expect(find.bySemanticsLabel(_resetZoomLabel), findsOneWidget);

    // 재생 중에도 확대 유지
    playback.isPlayingNotifier.value = true;
    await tester.pumpAndSettle();
    expect(_findCanvasZoom(tester).value.scale, zoomedScale);
    playback.isPlayingNotifier.value = false;
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel(_resetZoomLabel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      _findCanvasZoom(tester).value.scale,
      inExclusiveRange(1, zoomedScale),
    );
    await tester.pumpAndSettle();
    expect(_findCanvasZoom(tester).value, CanvasZoom.identity);
    expect(find.bySemanticsLabel(_resetZoomLabel), findsNothing);
  });
}
