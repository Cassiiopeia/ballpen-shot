import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_layer.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tool_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

const List<Size> _screenSizes = <Size>[Size(375, 667), Size(430, 932)];
// 세로 영상, 가로 영상
const List<double> _videoAspectRatios = <double>[9 / 16, 16 / 9];
const List<String> _toolLabels = <String>['프리셋', '색상', '선', '효과', '비디오'];

/// 도구 줄과 위 줄을 피한 영상 위 위치 (영상 왼쪽 가운데 부근)
Offset _findCanvasPosition(WidgetTester tester, Offset normalizedPosition) {
  final Rect canvasRect = tester.getRect(find.byType(EditorPointHandleLayer));
  return canvasRect.topLeft +
      Offset(
        canvasRect.width * normalizedPosition.dx,
        canvasRect.height * normalizedPosition.dy,
      );
}

void main() {
  for (final Size screenSize in _screenSizes) {
    for (final double videoAspectRatio in _videoAspectRatios) {
      testWidgets(
        '화면 $screenSize, 영상 비율 ${videoAspectRatio.toStringAsFixed(2)}: 넘침 없이 모든 도구 전환',
        (WidgetTester tester) async {
          await pumpEditorLayout(
            tester,
            screenSize: screenSize,
            videoAspectRatio: videoAspectRatio,
          );
          expect(find.byType(BsToolButton), findsNWidgets(5));
          expect(find.byType(BsScrubber), findsOneWidget);
          expect(find.text('공 위치를 찍어 주세요'), findsOneWidget);
          expect(tester.takeException(), isNull);

          for (final String toolLabel in _toolLabels.reversed) {
            await tester.tap(find.widgetWithText(BsToolButton, toolLabel));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: toolLabel);
          }

          // 같은 도구 다시 누르면 옵션 띠 닫힘
          await tester.tap(find.widgetWithText(BsToolButton, '프리셋'));
          await tester.pumpAndSettle();
          expect(readEditorState(tester).selectedTool, isNull);
          expect(tester.takeException(), isNull);

          // 화면 안에 모든 도구 버튼이 들어옴
          final Rect screenRect = Offset.zero & screenSize;
          for (final String toolLabel in _toolLabels) {
            final Rect buttonRect = tester.getRect(
              find.widgetWithText(BsToolButton, toolLabel),
            );
            expect(
              screenRect.contains(buttonRect.topLeft) &&
                  screenRect.contains(buttonRect.bottomRight),
              isTrue,
              reason: toolLabel,
            );
          }
        },
      );
    }
  }

  testWidgets('정지 상태 빈 곳 탭 > 현재 시각에 점 추가, 안내 문구 사라짐', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);
    playback.positionNotifier.value = const Duration(seconds: 1);

    await tester.tapAt(_findCanvasPosition(tester, const Offset(0.3, 0.6)));
    await tester.pumpAndSettle();

    final EditorState state = readEditorState(tester);
    expect(state.points, hasLength(1));
    expect(state.points.single.time, const Duration(seconds: 1));
    expect(state.points.single.position.dx, closeTo(0.3, 0.01));
    expect(state.points.single.position.dy, closeTo(0.6, 0.01));
    expect(find.text('공 위치를 찍어 주세요'), findsNothing);
  });

  testWidgets('좌우 반전 상태 탭 > 뒤집힌 영상 좌표로 점 추가', (WidgetTester tester) async {
    await pumpEditorLayout(tester);
    readEditorContainer(tester).read(editorProvider.notifier).toggleMirror();
    await tester.pumpAndSettle();

    final Rect canvasRect = tester.getRect(find.byType(EditorPointHandleLayer));
    await tester.tapAt(
      canvasRect.topLeft +
          Offset(canvasRect.width * 0.3, canvasRect.height * 0.6),
    );
    await tester.pumpAndSettle();

    final Offset position = readEditorState(tester).points.single.position;
    expect(position.dx, closeTo(0.7, 0.01));
    expect(position.dy, closeTo(0.6, 0.01));
  });

  testWidgets('손잡이 탭 > 그 시각으로 이동, 드래그 > 이동, 길게 누르기 > 삭제', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);
    final Offset firstHandle = _findCanvasPosition(
      tester,
      const Offset(0.3, 0.6),
    );
    await tester.tapAt(firstHandle);
    playback.positionNotifier.value = const Duration(seconds: 2);
    await tester.tapAt(_findCanvasPosition(tester, const Offset(0.5, 0.4)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(2));

    // 손잡이 탭
    await tester.tapAt(firstHandle);
    await tester.pumpAndSettle();
    expect(playback.positionNotifier.value, Duration.zero);
    expect(readEditorState(tester).selectedPointIndex, 0);
    expect(readEditorState(tester).points, hasLength(2));

    // 손잡이 드래그
    final Offset before = readEditorState(tester).points.first.position;
    await tester.dragFrom(firstHandle, const Offset(0, 60));
    await tester.pumpAndSettle();
    final Offset after = readEditorState(tester).points.first.position;
    expect(after.dy, greaterThan(before.dy));
    expect(after.dx, closeTo(before.dx, 0.01));

    // 손잡이 길게 누르기
    await tester.longPressAt(
      _findCanvasPosition(tester, const Offset(0.5, 0.4)),
    );
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(1));
  });

  testWidgets('재생 중에는 탭해도 점이 추가되지 않음', (WidgetTester tester) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);
    playback.isPlayingNotifier.value = true;
    await tester.pumpAndSettle();

    await tester.tapAt(_findCanvasPosition(tester, const Offset(0.3, 0.6)));
    await tester.pumpAndSettle();

    expect(readEditorState(tester).points, isEmpty);
    expect(find.text('공 위치를 찍어 주세요'), findsNothing);
  });

  testWidgets('재생 줄: 재생·정지 전환, 프레임 이동', (WidgetTester tester) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);

    await tester.tap(find.bySemanticsLabel('다음 프레임'));
    await tester.tap(find.bySemanticsLabel('다음 프레임'));
    await tester.tap(find.bySemanticsLabel('이전 프레임'));
    await tester.pumpAndSettle();
    expect(
      playback.positionNotifier.value,
      const Duration(microseconds: 16667),
    );

    await tester.tap(find.bySemanticsLabel('재생'));
    await tester.pumpAndSettle();
    expect(playback.isPlayingNotifier.value, isTrue);
    expect(find.bySemanticsLabel('정지'), findsOneWidget);
  });

  testWidgets('닫기 버튼 > onClosePressed 호출', (WidgetTester tester) async {
    int closePressedCount = 0;
    await pumpEditorLayout(tester, onClosePressed: () => closePressedCount++);

    await tester.tap(find.bySemanticsLabel('닫기'));
    expect(closePressedCount, 1);
  });
}
