import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_surface.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_glow.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tool_button.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 테마 적용 화면 가운데에 대상 위젯 배치
Future<void> pumpComponent(WidgetTester tester, Widget component) {
  return tester.pumpWidget(
    MaterialApp(
      theme: buildBsTheme(),
      home: Scaffold(body: Center(child: component)),
    ),
  );
}

void main() {
  test('궤적 팔레트: 색 10개와 이름 10개', () {
    expect(BsColors.trajectoryPalette, hasLength(10));
    expect(BsColors.trajectoryPaletteNames, hasLength(10));
    expect(BsColors.trajectoryPalette.toSet(), hasLength(10));
  });

  testWidgets('BsPanel: 자식 렌더', (WidgetTester tester) async {
    await pumpComponent(
      tester,
      const BsPanel(
        padding: EdgeInsets.all(BsSpacing.md),
        child: Text('패널'),
      ),
    );
    expect(find.text('패널'), findsOneWidget);
    expect(find.byType(BsSurface), findsOneWidget);
  });

  testWidgets('BsToolButton: 탭 콜백, 60x60, 선택 Semantics', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semanticsHandle = tester.ensureSemantics();
    int pressedCount = 0;
    Widget buildButton({required bool isSelected}) => BsToolButton(
      icon: Icons.palette_outlined,
      label: '색상',
      isSelected: isSelected,
      onPressed: () => pressedCount++,
    );

    await pumpComponent(tester, buildButton(isSelected: false));
    expect(
      tester.getSize(find.byType(AnimatedContainer)),
      const Size.square(BsSizes.toolButton),
    );
    expect(
      tester.getSemantics(find.byType(BsToolButton)),
      containsSemantics(label: '색상', isButton: true, isSelected: false),
    );

    await tester.tap(find.byType(BsToolButton));
    await tester.pumpAndSettle();
    expect(pressedCount, 1);

    await pumpComponent(tester, buildButton(isSelected: true));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(BsToolButton)),
      containsSemantics(label: '색상', isButton: true, isSelected: true),
    );
    semanticsHandle.dispose();
  });

  testWidgets('BsOptionTile: 아이콘·값 라벨, 탭 콜백, 선택 Semantics', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semanticsHandle = tester.ensureSemantics();
    int pressedCount = 0;
    Widget buildTile({required bool isSelected}) => BsOptionTile(
      label: '두께',
      valueLabel: '보통',
      icon: Icons.line_weight,
      isSelected: isSelected,
      onPressed: () => pressedCount++,
    );

    await pumpComponent(tester, buildTile(isSelected: false));
    expect(find.text('두께'), findsOneWidget);
    expect(find.text('보통'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AnimatedContainer)).height,
      BsSizes.optionTileHeight,
    );
    expect(
      tester.getSemantics(find.byType(BsOptionTile)),
      containsSemantics(label: '두께', value: '보통', isSelected: false),
    );

    await tester.tap(find.byType(BsOptionTile));
    await tester.pumpAndSettle();
    expect(pressedCount, 1);

    await pumpComponent(tester, buildTile(isSelected: true));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(BsOptionTile)),
      containsSemantics(label: '두께', isButton: true, isSelected: true),
    );
    semanticsHandle.dispose();
  });

  testWidgets('BsOptionTile: preview가 있으면 아이콘 대신 그림', (
    WidgetTester tester,
  ) async {
    const Key previewKey = Key('preview');
    await pumpComponent(
      tester,
      BsOptionTile(
        label: '네온',
        icon: Icons.brush,
        preview: const ColoredBox(key: previewKey, color: BsColors.accent),
        isSelected: false,
        onPressed: () {},
      ),
    );
    expect(find.byKey(previewKey), findsOneWidget);
    expect(find.byIcon(Icons.brush), findsNothing);
    expect(tester.getSize(find.byKey(previewKey)).height, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('BsPillButton: 탭 콜백, 비활성 시 탭 무시', (WidgetTester tester) async {
    final SemanticsHandle semanticsHandle = tester.ensureSemantics();
    int pressedCount = 0;
    await pumpComponent(
      tester,
      BsPillButton(
        label: '영상 고르기',
        icon: Icons.video_library_outlined,
        isPrimary: true,
        onPressed: () => pressedCount++,
      ),
    );
    await tester.tap(find.text('영상 고르기'));
    await tester.pumpAndSettle();
    expect(pressedCount, 1);
    expect(
      tester.getSemantics(find.byType(BsPillButton)),
      containsSemantics(label: '영상 고르기', isButton: true, isEnabled: true),
    );

    await pumpComponent(
      tester,
      const BsPillButton(label: '영상 고르기', onPressed: null),
    );
    await tester.tap(find.text('영상 고르기'));
    await tester.pumpAndSettle();
    expect(pressedCount, 1);
    expect(
      tester.getSemantics(find.byType(BsPillButton)),
      containsSemantics(label: '영상 고르기', isButton: true, isEnabled: false),
    );
    semanticsHandle.dispose();
  });

  testWidgets('BsIconButton: 탭 콜백, 터치 대상 44 이상, 반투명 바탕 선택', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semanticsHandle = tester.ensureSemantics();
    int pressedCount = 0;
    await pumpComponent(
      tester,
      BsIconButton(
        icon: Icons.close,
        semanticLabel: '닫기',
        onPressed: () => pressedCount++,
      ),
    );
    expect(find.byType(BsSurface), findsOneWidget);
    final Size buttonSize = tester.getSize(find.byType(BsIconButton));
    expect(buttonSize.width, greaterThanOrEqualTo(BsSizes.touchTarget));
    expect(buttonSize.height, greaterThanOrEqualTo(BsSizes.touchTarget));
    expect(
      tester.getSemantics(find.byType(BsIconButton)),
      containsSemantics(label: '닫기', isButton: true),
    );
    await tester.tap(find.byType(BsIconButton));
    await tester.pumpAndSettle();
    expect(pressedCount, 1);

    await pumpComponent(
      tester,
      BsIconButton(
        icon: Icons.close,
        semanticLabel: '닫기',
        hasBackground: false,
        onPressed: () {},
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    semanticsHandle.dispose();
  });

  testWidgets('BsColorSwatch: 탭 콜백, 터치 대상 44, 선택 Semantics', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semanticsHandle = tester.ensureSemantics();
    int pressedCount = 0;
    Widget buildSwatch({required bool isSelected}) => BsColorSwatch(
      color: BsColors.trajectoryPalette.first,
      semanticLabel: BsColors.trajectoryPaletteNames.first,
      isSelected: isSelected,
      onPressed: () => pressedCount++,
    );

    await pumpComponent(tester, buildSwatch(isSelected: false));
    expect(
      tester.getSize(find.byType(BsColorSwatch)),
      const Size.square(BsSizes.touchTarget),
    );
    expect(
      tester.getSemantics(find.byType(BsColorSwatch)),
      containsSemantics(label: '빨강', isButton: true, isSelected: false),
    );
    await tester.tap(find.byType(BsColorSwatch));
    await tester.pumpAndSettle();
    expect(pressedCount, 1);

    await pumpComponent(tester, buildSwatch(isSelected: true));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(BsColorSwatch)),
      containsSemantics(label: '빨강', isButton: true, isSelected: true),
    );
    semanticsHandle.dispose();
  });

  group('BsScrubber', () {
    const double scrubberWidth = 300;
    late List<double> changedValues;
    late List<double> startValues;
    late List<double> endValues;

    Future<void> pumpScrubber(WidgetTester tester) {
      changedValues = <double>[];
      startValues = <double>[];
      endValues = <double>[];
      return pumpComponent(
        tester,
        SizedBox(
          width: scrubberWidth,
          child: BsScrubber(
            value: 0.25,
            markers: const <double>[0.1, 0.5, 0.9],
            onChanged: changedValues.add,
            onChangeStart: startValues.add,
            onChangeEnd: endValues.add,
          ),
        ),
      );
    }

    testWidgets('터치 영역 높이 44', (WidgetTester tester) async {
      await pumpScrubber(tester);
      expect(
        tester.getSize(find.byType(BsScrubber)),
        const Size(scrubberWidth, BsSizes.touchTarget),
      );
    });

    testWidgets('탭: 누른 위치 값으로 시작·변경·끝 1회씩', (WidgetTester tester) async {
      await pumpScrubber(tester);
      await tester.tap(find.byType(BsScrubber));
      await tester.pumpAndSettle();
      expect(changedValues, hasLength(1));
      expect(changedValues.single, closeTo(0.5, 0.01));
      expect(startValues, hasLength(1));
      expect(endValues, hasLength(1));
    });

    testWidgets('수평 드래그: 0..1 값, 영역 밖은 끝값으로 고정', (WidgetTester tester) async {
      await pumpScrubber(tester);
      final Offset leftCenter =
          tester.getCenter(find.byType(BsScrubber)) -
          const Offset(scrubberWidth / 2 - 30, 0);
      final TestGesture gesture = await tester.startGesture(leftCenter);
      await gesture.moveBy(const Offset(60, 0));
      await gesture.moveBy(const Offset(90, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(500, 0));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(changedValues.length, greaterThanOrEqualTo(2));
      expect(
        changedValues,
        everyElement(allOf(greaterThanOrEqualTo(0), lessThanOrEqualTo(1))),
      );
      expect(changedValues.last, 1);
      expect(startValues, hasLength(1));
      expect(endValues, <double>[1]);
    });
  });

  testWidgets('BsSurface: 둥근 사각형·원, 영상 위 스타일, glow, 블러 없음', (
    WidgetTester tester,
  ) async {
    await pumpComponent(
      tester,
      const Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BsSurface(child: SizedBox(width: 80, height: 40)),
          BsSurface(isCircle: true, child: SizedBox.square(dimension: 40)),
          BsSurface(
            style: BsSurfaceStyle.videoOverlay,
            glow: BsGlow.primaryButton,
            child: SizedBox(width: 80, height: 40),
          ),
        ],
      ),
    );
    expect(find.byType(BackdropFilter), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BsSegmentedControl: 모든 값 표시, 누르면 바로 선택값 전달', (
    WidgetTester tester,
  ) async {
    int selectedValue = 1;
    await pumpComponent(
      tester,
      StatefulBuilder(
        builder: (BuildContext context, StateSetter setState) =>
            BsSegmentedControl<int>(
              options: const <BsSegmentOption<int>>[
                BsSegmentOption<int>(label: '0.5배', value: 0),
                BsSegmentOption<int>(label: '1배', value: 1),
                BsSegmentOption<int>(label: '2배', value: 2),
              ],
              selectedValue: selectedValue,
              onChanged: (int value) => setState(() => selectedValue = value),
            ),
      ),
    );
    expect(find.text('0.5배'), findsOneWidget);
    expect(find.text('2배'), findsOneWidget);
    await tester.tap(find.text('2배'));
    await tester.pumpAndSettle();
    expect(selectedValue, 2);
  });

  testWidgets('showBsBottomSheet: 단색 패널 안에 내용 표시', (WidgetTester tester) async {
    await pumpComponent(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () => showBsBottomSheet<void>(
            context: context,
            builder: (_) => const Text('시트 내용'),
          ),
          child: const Text('열기'),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('시트 내용'), findsOneWidget);
    expect(find.byType(BsPanel), findsOneWidget);
  });

  testWidgets('showBsConfirmDialog: 선택 본문 표시, 확인은 true', (
    WidgetTester tester,
  ) async {
    bool? result;
    await pumpComponent(
      tester,
      Builder(
        builder: (BuildContext context) => TextButton(
          onPressed: () async => result = await showBsConfirmDialog(
            context: context,
            title: '제목',
            message: '본문',
            confirmLabel: '닫기',
            cancelLabel: '취소',
            isDestructive: true,
          ),
          child: const Text('열기'),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('본문'), findsOneWidget);
    await tester.tap(find.text('닫기'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });
}
