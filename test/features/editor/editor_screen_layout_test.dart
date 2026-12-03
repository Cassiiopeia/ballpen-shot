import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_layer.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/components/bs_play_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tab_bar.dart';
import 'package:ballpen_shot/presentation/design/components/bs_timeline_ruler.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

const List<Size> _screenSizes = <Size>[
  Size(375, 667),
  Size(390, 844),
  Size(430, 932),
];
// 세로 영상, 가로 영상
const List<double> _videoAspectRatios = <double>[9 / 16, 16 / 9];
const List<String> _tabLabels = <String>['재생', '프리셋', '색상', '효과', '영상'];

Finder _findTab(String label) => find.descendant(
  of: find.byType(BsTabBar<EditorTab>),
  matching: find.text(label),
);

/// 영상 위 위치 (영상 안쪽 비율 좌표)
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
        '화면 $screenSize, 영상 비율 ${videoAspectRatio.toStringAsFixed(2)}: 넘침 없이 모든 탭 전환',
        (WidgetTester tester) async {
          await pumpEditorLayout(
            tester,
            screenSize: screenSize,
            videoAspectRatio: videoAspectRatio,
          );
          // 재생 탭: 눈금자, 전체 바, 재생 버튼, 시간·프레임, 상황별 한 줄
          expect(find.byType(BsTimelineRuler), findsOneWidget);
          expect(find.byType(BsScrubber), findsOneWidget);
          expect(find.byType(BsPlayButton), findsOneWidget);
          expect(find.text('0:00.00'), findsOneWidget);
          expect(find.text('점 찍기'), findsOneWidget);
          expect(tester.takeException(), isNull);

          // 이름이 항상 보이는 탭 5개
          for (final String tabLabel in _tabLabels) {
            expect(_findTab(tabLabel), findsOneWidget, reason: tabLabel);
          }
          for (final String tabLabel in _tabLabels.reversed) {
            await tester.tap(_findTab(tabLabel));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: tabLabel);
          }
          expect(readEditorState(tester).selectedTab, EditorTab.playback);

          // 화면 안에 모든 탭이 들어옴
          final Rect screenRect = Offset.zero & screenSize;
          for (final String tabLabel in _tabLabels) {
            final Rect tabRect = tester.getRect(_findTab(tabLabel));
            expect(
              screenRect.contains(tabRect.topLeft) &&
                  screenRect.contains(tabRect.bottomRight),
              isTrue,
              reason: tabLabel,
            );
          }
        },
      );
    }
  }

  testWidgets('영상 아래 도크에 탭이 있고 영상 위에는 세로 도구 줄이 없음', (
    WidgetTester tester,
  ) async {
    await pumpEditorLayout(tester);
    final Rect tabBarRect = tester.getRect(find.byType(BsTabBar<EditorTab>));
    final Rect canvasRect = tester.getRect(find.byType(EditorPointHandleLayer));
    expect(tabBarRect.top, greaterThan(canvasRect.bottom));
  });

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
    expect(find.text('점 찍기'), findsNothing);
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
    // 타구가 선택된 뒤에는 빈 곳 오래 누르기로 점 추가
    await tester.longPressAt(
      _findCanvasPosition(tester, const Offset(0.5, 0.4)),
    );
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
    expect(find.text('점 찍기'), findsNothing);
  });

  testWidgets('재생 탭: 재생·정지 전환, -10/-1/+1/+10 프레임 이동', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);

    await tester.tap(find.text('+10'));
    await tester.tap(find.text('+1'));
    await tester.tap(find.text('-1'));
    await tester.pumpAndSettle();
    expect(playback.toFrameIndex(playback.positionNotifier.value), 10);
    await tester.tap(find.text('-10'));
    await tester.pumpAndSettle();
    expect(playback.toFrameIndex(playback.positionNotifier.value), 0);

    await tester.tap(find.byType(BsPlayButton));
    await tester.pumpAndSettle();
    expect(playback.isPlayingNotifier.value, isTrue);
    expect(find.bySemanticsLabel('정지'), findsOneWidget);
  });

  testWidgets('눈금자 조그: 끄는 만큼 프레임이 움직이고 놓으면 그 자리에 멈춤', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);
    // 큰 시간·프레임 숫자는 항상 표시
    expect(find.text('프레임 0 / 240 · 60fps'), findsOneWidget);

    // 왼쪽으로 끌면 뒤 프레임 (프레임 하나당 BsSizes.rulerFramePixels)
    await tester.drag(find.byType(BsTimelineRuler), const Offset(-200, 0));
    await tester.pumpAndSettle();
    final int forwardFrame = playback.toFrameIndex(
      playback.positionNotifier.value,
    );
    expect(forwardFrame, greaterThan(30));
    expect(forwardFrame, lessThan(55));
    expect(find.textContaining('프레임 $forwardFrame / 240'), findsOneWidget);

    // 오른쪽으로 끌면 앞 프레임
    await tester.drag(find.byType(BsTimelineRuler), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(
      playback.toFrameIndex(playback.positionNotifier.value),
      lessThan(forwardFrame),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('속도 세그먼트: 값 전체가 보이고 선택이 즉시 반영', (WidgetTester tester) async {
    await pumpEditorLayout(tester);
    expect(find.text('0.25x'), findsOneWidget);
    expect(find.text('0.5x'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);

    await tester.tap(find.text('0.25x'));
    await tester.pump();
    expect(readEditorState(tester).playbackSpeed, 0.25);
  });

  testWidgets('닫기 버튼 > onClosePressed 호출', (WidgetTester tester) async {
    int closePressedCount = 0;
    await pumpEditorLayout(tester, onClosePressed: () => closePressedCount++);

    await tester.tap(find.bySemanticsLabel('닫기'));
    expect(closePressedCount, 1);
  });
}
