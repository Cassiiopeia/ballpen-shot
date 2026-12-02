import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/color_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/effect_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/line_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/preset_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/video_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// 가장 좁은 옵션 띠 안쪽 폭 (375 화면 - 좌우 가장자리)
const double _narrowBandWidth = 375 - BsSpacing.screenEdge * 2;

Future<void> _pumpPanel(WidgetTester tester, Widget panel) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildBsTheme(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: _narrowBandWidth,
              height: BsSizes.optionBandHeight,
              child: panel,
            ),
          ),
        ),
      ),
    ),
  );
}

EditorState _readEditorState(WidgetTester tester, Type panelType) {
  return ProviderScope.containerOf(
    tester.element(find.byType(panelType)),
  ).read(editorProvider);
}

void main() {
  testWidgets('프리셋 패널: 14종 타일, 기본 투어, 탭하면 스타일 적용', (WidgetTester tester) async {
    await _pumpPanel(tester, const PresetOptionPanel());
    expect(find.byType(BsOptionTile, skipOffstage: false), findsNWidgets(14));
    expect(
      _readEditorState(tester, PresetOptionPanel).selectedPresetId,
      'tour',
    );

    // 투어·클린이 앞에 붙어 네온은 스크롤 뒤쪽
    await tester.ensureVisible(find.text('네온'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('네온'));
    await tester.pumpAndSettle();

    final EditorState state = _readEditorState(tester, PresetOptionPanel);
    expect(state.selectedPresetId, 'neon');
    expect(state.style.glowLevel, TrajectoryEffectLevel.strong);
    expect(tester.takeException(), isNull);
  });

  testWidgets('색상 패널: 견본 10개, 색 선택과 그라데이션 켜기', (WidgetTester tester) async {
    await _pumpPanel(tester, const ColorOptionPanel());
    expect(find.byType(BsColorSwatch, skipOffstage: false), findsNWidgets(10));

    await tester.tap(find.bySemanticsLabel('빨강'));
    await tester.pumpAndSettle();
    EditorState state = _readEditorState(tester, ColorOptionPanel);
    expect(state.style.color, BsColors.trajectoryPalette.first);
    expect(state.selectedPresetId, isNull);
    expect(state.style.gradientEndColor, isNull);

    await tester.tap(find.text('그라데이션'));
    await tester.pumpAndSettle();
    state = _readEditorState(tester, ColorOptionPanel);
    expect(state.style.gradientEndColor, BsColors.trajectoryPalette[1]);
    expect(find.text('켬'), findsOneWidget);

    await tester.tap(find.text('그라데이션'));
    await tester.pumpAndSettle();
    expect(
      _readEditorState(tester, ColorOptionPanel).style.gradientEndColor,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('선 패널: 두께·꼬리·선 끝이 다음 값으로 순환', (WidgetTester tester) async {
    await _pumpPanel(tester, const LineOptionPanel());
    // 기본 투어 프리셋 두께 9 = 굵게
    expect(find.text('굵게'), findsOneWidget);

    await tester.tap(find.text('두께'));
    await tester.tap(find.text('꼬리'));
    await tester.tap(find.text('선 끝'));
    await tester.pumpAndSettle();

    final TrajectoryStyle style = _readEditorState(
      tester,
      LineOptionPanel,
    ).style;
    expect(style.thickness, 3);
    expect(style.tail, TrajectoryTail.long);
    expect(style.lineEnd, TrajectoryLineEnd.tapered);
    expect(find.text('가늘게'), findsOneWidget);
    expect(find.text('길게'), findsOneWidget);
    expect(find.text('뾰족하게'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('효과 패널: 글로우·그림자 순환, 가장자리·지면 페이드 끄기, 페이드·공 표식 켜기', (
    WidgetTester tester,
  ) async {
    await _pumpPanel(tester, const EffectOptionPanel());

    await tester.tap(find.text('글로우'));
    await tester.tap(find.text('그림자'));
    await tester.ensureVisible(find.text('가장자리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('가장자리'));
    await tester.ensureVisible(find.text('지면 페이드'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('지면 페이드'));
    await tester.ensureVisible(find.text('페이드'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('페이드'));
    await tester.ensureVisible(find.text('공 표식'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('공 표식'));
    await tester.pumpAndSettle();

    final TrajectoryStyle style = _readEditorState(
      tester,
      EffectOptionPanel,
    ).style;
    expect(style.glowLevel, TrajectoryEffectLevel.soft);
    expect(style.shadowLevel, TrajectoryEffectLevel.soft);
    // 기본이 꺼짐이라 타일을 누르면 켜짐 (타일 제거는 #79 범위)
    expect(style.hasEdge, isTrue);
    expect(style.isGroundFadeEnabled, isFalse);
    expect(style.isFadeOutEnabled, isTrue);
    expect(style.hasBallMarker, isTrue);
    // 페이드 켬은 값 문구로 뜻 전달
    expect(find.text('착지 후'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('효과 패널: 타일 8개, 375 폭에서 넘침 없이 다섯째 타일이 걸쳐 보임', (
    WidgetTester tester,
  ) async {
    await _pumpPanel(tester, const EffectOptionPanel());
    expect(tester.takeException(), isNull);
    expect(find.byType(BsOptionTile, skipOffstage: false), findsNWidgets(8));

    final Rect bandRect = tester.getRect(find.byType(EffectOptionPanel));
    final List<Rect> tileRects = <Rect>[
      for (final Element tile
          in find.byType(BsOptionTile, skipOffstage: false).evaluate())
        tester.getRect(find.byWidget(tile.widget, skipOffstage: false)),
    ];
    expect(tileRects[3].right, lessThanOrEqualTo(bandRect.right));
    expect(tileRects[4].left, lessThan(bandRect.right));
    expect(tileRects[4].right, greaterThan(bandRect.right));
  });

  testWidgets('효과 패널: 원근·잔상이 끔 > 약하게 > 강하게 > 끔 순환', (
    WidgetTester tester,
  ) async {
    await _pumpPanel(tester, const EffectOptionPanel());
    TrajectoryStyle readStyle() =>
        _readEditorState(tester, EffectOptionPanel).style;
    // 원근은 기본 투어 프리셋의 강하게(strong), 잔상은 끔에서 시작
    expect(readStyle().depthLevel, TrajectoryEffectLevel.strong);
    expect(readStyle().streakLevel, TrajectoryEffectLevel.off);

    const List<TrajectoryEffectLevel> expectedDepthLevels =
        <TrajectoryEffectLevel>[
          TrajectoryEffectLevel.off,
          TrajectoryEffectLevel.soft,
          TrajectoryEffectLevel.strong,
        ];
    const List<TrajectoryEffectLevel> expectedStreakLevels =
        <TrajectoryEffectLevel>[
          TrajectoryEffectLevel.soft,
          TrajectoryEffectLevel.strong,
          TrajectoryEffectLevel.off,
        ];
    for (int cycleIndex = 0; cycleIndex < 3; cycleIndex++) {
      await tester.tap(find.text('원근'));
      await tester.tap(find.text('잔상'));
      await tester.pumpAndSettle();
      expect(readStyle().depthLevel, expectedDepthLevels[cycleIndex]);
      expect(readStyle().streakLevel, expectedStreakLevels[cycleIndex]);
    }

    // 스크롤 뒤쪽 타일도 끌어와 누를 수 있음
    await tester.ensureVisible(find.text('공 표식'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('공 표식'));
    await tester.pumpAndSettle();
    expect(readStyle().hasBallMarker, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('비디오 패널: 속도 순환, 좌우 반전, 전체 궤적', (WidgetTester tester) async {
    await _pumpPanel(tester, const VideoOptionPanel());
    expect(find.text('1x'), findsOneWidget);

    await tester.tap(find.text('속도'));
    await tester.tap(find.text('좌우 반전'));
    await tester.tap(find.text('전체 궤적'));
    await tester.pumpAndSettle();

    final EditorState state = _readEditorState(tester, VideoOptionPanel);
    expect(state.playbackSpeed, 0.25);
    expect(state.isMirrored, isTrue);
    expect(state.isFullPathVisible, isTrue);
    expect(find.text('0.25x'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
