import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_canvas_gesture_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_screen_layout.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_editor_playback.dart';

/// 편집 화면 배치를 가짜 재생 조작과 단색 영상으로 띄움
Future<FakeEditorPlayback> pumpEditorLayout(
  WidgetTester tester, {
  Size screenSize = const Size(375, 667),
  double videoAspectRatio = 9 / 16,
  VoidCallback? onClosePressed,
  VoidCallback? onDonePressed,
  VoidCallback? onExportPressed,
  List<Override> overrides = const <Override>[],
  double textScaleFactor = 1,
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final FakeEditorPlayback playback = FakeEditorPlayback();
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: buildBsTheme(),
        // 맥동 애니메이션을 꺼 pumpAndSettle이 끝나게 함 (시스템 '동작 줄이기'와 같은 경로)
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: TextScaler.linear(textScaleFactor),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: EditorScreenLayout(
            playback: playback,
            video: const ColoredBox(color: Colors.blueGrey),
            videoAspectRatio: videoAspectRatio,
            onClosePressed: onClosePressed ?? () {},
            onDonePressed: onDonePressed,
            onExportPressed: onExportPressed,
          ),
        ),
      ),
    ),
  );
  return playback;
}

ProviderContainer readEditorContainer(WidgetTester tester) {
  return ProviderScope.containerOf(
    tester.element(find.byType(EditorScreenLayout)),
  );
}

EditorState readEditorState(WidgetTester tester) {
  return readEditorContainer(tester).read(editorProvider);
}

/// 뷰포트(영상이 보이는 틀) 안 비율 위치 > 화면 위치
Offset findViewportPosition(WidgetTester tester, Offset viewportFraction) {
  final Rect viewportRect = tester.getRect(
    find.byType(EditorCanvasGestureLayer),
  );
  return viewportRect.topLeft +
      Offset(
        viewportRect.width * viewportFraction.dx,
        viewportRect.height * viewportFraction.dy,
      );
}

/// 아래 탭 선택 (재생 탭이 아닌 패널의 옵션을 쓰는 시험용)
Future<void> selectEditorTab(WidgetTester tester, EditorTab tab) async {
  readEditorContainer(tester).read(editorProvider.notifier).selectTab(tab);
  await tester.pumpAndSettle();
}
