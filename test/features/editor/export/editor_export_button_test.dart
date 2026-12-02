import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';

import '../editor_layout_test_harness.dart';

void main() {
  for (final Size screenSize in const <Size>[Size(375, 667), Size(430, 932)]) {
    testWidgets('$screenSize: 영상 저장 버튼은 궤적이 있을 때만 눌리고 넘침 없음', (
      WidgetTester tester,
    ) async {
      var pressCount = 0;
      await pumpEditorLayout(
        tester,
        screenSize: screenSize,
        onDonePressed: () {},
        onExportPressed: () => pressCount++,
      );
      await selectEditorTab(tester, EditorTab.video);

      expect(find.text('영상 저장'), findsOneWidget);
      await tester.tap(find.text('영상 저장'), warnIfMissed: false);
      expect(pressCount, 0);

      readEditorContainer(tester)
          .read(editorProvider.notifier)
          .addOrReplacePoint(Duration.zero, const Offset(0.3, 0.5));
      await tester.pump();
      await tester.tap(find.text('영상 저장'));
      expect(pressCount, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('저장 불가(onExportPressed 없음)면 버튼 숨김', (WidgetTester tester) async {
    await pumpEditorLayout(tester);
    await selectEditorTab(tester, EditorTab.video);

    expect(find.text('영상 저장'), findsNothing);
  });
}
