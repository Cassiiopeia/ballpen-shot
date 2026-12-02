import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../library/shot_test_factory.dart';
import 'editor_layout_test_harness.dart';

List<Override> _createMemoryLibraryOverrides({
  List<Shot> savedShots = const <Shot>[],
}) {
  return [
    shotRepositoryProvider.overrideWithValue(
      MemoryShotRepository(initialIndex: ShotLibraryIndex(shots: savedShots)),
    ),
  ];
}

void main() {
  testWidgets('저장할 수 없으면(웹) 완료·별·기본값 버튼 없음', (WidgetTester tester) async {
    await pumpEditorLayout(tester);
    await selectEditorTab(tester, EditorTab.preset);

    expect(find.text('완료'), findsNothing);
    expect(find.text('기본값으로 사용'), findsNothing);
    expect(find.byIcon(Icons.star_border_rounded), findsNothing);
  });

  for (final Size screenSize in const <Size>[
    Size(375, 667),
    Size(390, 844),
    Size(430, 932),
  ]) {
    testWidgets('저장 가능 $screenSize: 완료·기본값 버튼이 넘침 없이 보임', (
      WidgetTester tester,
    ) async {
      var donePressCount = 0;
      await pumpEditorLayout(
        tester,
        screenSize: screenSize,
        onDonePressed: () => donePressCount++,
        overrides: _createMemoryLibraryOverrides(
          savedShots: <Shot>[
            createTestShot(id: 'saved', createdAt: DateTime(2026, 12, 2)),
          ],
        ),
      );
      // 저장된 샷 편집 + 확대 상태(원래 크기 버튼)까지 위 줄이 가장 붐비는 경우
      readEditorContainer(tester)
          .read(editorSessionProvider.notifier)
          .open(
            EditorSession.savedShot(
              createTestShot(id: 'saved', createdAt: DateTime(2026, 12, 2)),
            ),
          );
      await tester.pumpAndSettle();
      tester
          .widget<EditorVideoCanvas>(find.byType(EditorVideoCanvas))
          .canvasZoom
          .value = const CanvasZoom(
        scale: 2,
        translation: Offset.zero,
      );
      await tester.pumpAndSettle();

      await selectEditorTab(tester, EditorTab.preset);
      expect(find.byIcon(Icons.zoom_in_map_rounded), findsOneWidget);
      expect(find.byIcon(Icons.star_border_rounded), findsOneWidget);
      expect(find.text('기본값으로 사용'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.widgetWithText(BsPillButton, '완료'));
      expect(donePressCount, 1);
    });
  }

  testWidgets('새 영상에는 별이 없고, 저장된 샷에서는 별로 즐겨찾기를 켜고 끔', (
    WidgetTester tester,
  ) async {
    final Shot savedShot = createTestShot(
      id: 'saved',
      createdAt: DateTime(2026, 12, 2),
    );
    await pumpEditorLayout(
      tester,
      onDonePressed: () {},
      overrides: _createMemoryLibraryOverrides(savedShots: <Shot>[savedShot]),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star_border_rounded), findsNothing);

    final ProviderContainer container = readEditorContainer(tester);
    container
        .read(editorSessionProvider.notifier)
        .open(EditorSession.savedShot(savedShot));
    await tester.pumpAndSettle();

    bool isFavorite() => container
        .read(shotLibraryProvider)
        .requireValue
        .shots
        .single
        .isFavorite;

    await tester.tap(
      find.widgetWithIcon(BsIconButton, Icons.star_border_rounded),
    );
    await tester.pumpAndSettle();
    expect(isFavorite(), isTrue);
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);

    await tester.tap(find.widgetWithIcon(BsIconButton, Icons.star_rounded));
    await tester.pumpAndSettle();
    expect(isFavorite(), isFalse);
  });

  testWidgets('기본값으로 사용 > 체크 + "기본값", 스타일을 바꾸면 다시 지정 가능', (
    WidgetTester tester,
  ) async {
    await pumpEditorLayout(
      tester,
      onDonePressed: () {},
      overrides: _createMemoryLibraryOverrides(),
    );
    await selectEditorTab(tester, EditorTab.preset);
    final ProviderContainer container = readEditorContainer(tester);

    await tester.tap(find.text('기본값으로 사용'));
    await tester.pumpAndSettle();
    expect(find.text('기본값'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(
      container.read(shotLibraryProvider).requireValue.defaultStyle,
      trajectoryPresets.first.style,
    );

    container.read(editorProvider.notifier).applyPreset(trajectoryPresets[3]);
    await tester.pumpAndSettle();
    expect(find.text('기본값으로 사용'), findsOneWidget);
    expect(find.text('기본값'), findsNothing);
  });
}
