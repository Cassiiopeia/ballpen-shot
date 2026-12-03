import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/color_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_speed_control.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/effect_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/preset_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/video_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_preview_card.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// 가장 좁은 화면 폭
const double _narrowScreenWidth = 375;

Future<void> _pumpPanel(WidgetTester tester, Widget panel) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: buildBsTheme(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: _narrowScreenWidth,
              height: BsSizes.editorPanelHeight,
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

/// 이름이 붙은 옵션 칸 안의 선택지 (같은 문구가 여러 칸에 있어도 그 칸만)
Finder _findOption(String fieldLabel, String optionLabel) {
  return find.descendant(
    of: find.widgetWithText(EditorOptionField, fieldLabel),
    matching: find.text(optionLabel),
  );
}

void main() {
  testWidgets('프리셋 탭: 큰 카드 14종, 기본 투어, 탭하면 스타일 적용', (
    WidgetTester tester,
  ) async {
    await _pumpPanel(tester, const PresetOptionPanel());
    expect(find.byType(BsPreviewCard, skipOffstage: false), findsNWidgets(14));
    expect(
      _readEditorState(tester, PresetOptionPanel).selectedPresetId,
      'tour',
    );

    await tester.ensureVisible(find.text('네온'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('네온'));
    await tester.pumpAndSettle();

    final EditorState state = _readEditorState(tester, PresetOptionPanel);
    expect(state.selectedPresetId, 'neon');
    expect(state.style.glowLevel, TrajectoryEffectLevel.strong);
    expect(tester.takeException(), isNull);
  });

  testWidgets('프리셋 탭: 두께·꼬리·선 끝 값 전체가 보이고, 누르면 즉시 반영', (
    WidgetTester tester,
  ) async {
    await _pumpPanel(tester, const PresetOptionPanel());
    for (final String optionLabel in <String>[
      '가늘게',
      '보통',
      '굵게',
      '전체',
      '길게',
      '짧게',
      '둥글게',
      '뾰족하게',
    ]) {
      expect(find.text(optionLabel), findsOneWidget, reason: optionLabel);
    }

    await tester.tap(find.text('가늘게'));
    await tester.tap(find.text('길게'));
    await tester.tap(find.text('뾰족하게'));
    await tester.pumpAndSettle();

    final TrajectoryStyle style = _readEditorState(
      tester,
      PresetOptionPanel,
    ).style;
    expect(style.thickness, 3);
    expect(style.tail, TrajectoryTail.long);
    expect(style.lineEnd, TrajectoryLineEnd.tapered);
    expect(
      _readEditorState(tester, PresetOptionPanel).selectedPresetId,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('색상 탭: 견본 10개, 색 선택 시 정점 색 해제, 그라데이션 켬·끔', (
    WidgetTester tester,
  ) async {
    await _pumpPanel(tester, const ColorOptionPanel());
    expect(find.byType(BsColorSwatch), findsNWidgets(10));
    ProviderScope.containerOf(tester.element(find.byType(ColorOptionPanel)))
        .read(editorProvider.notifier)
        .updateStyle(
          (TrajectoryStyle style) =>
              style.copyWith(peakColor: () => BsColors.trajectoryPalette.first),
        );
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('빨강'));
    await tester.pumpAndSettle();
    EditorState state = _readEditorState(tester, ColorOptionPanel);
    expect(state.style.color, BsColors.trajectoryPalette.first);
    expect(state.style.peakColor, isNull);
    expect(state.selectedPresetId, isNull);
    expect(state.style.gradientEndColor, isNull);

    await tester.tap(find.text('켬'));
    await tester.pumpAndSettle();
    state = _readEditorState(tester, ColorOptionPanel);
    expect(state.style.gradientEndColor, BsColors.trajectoryPalette[1]);

    await tester.tap(find.text('끔'));
    await tester.pumpAndSettle();
    expect(
      _readEditorState(tester, ColorOptionPanel).style.gradientEndColor,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('효과 탭: 가장자리 없이 7칸, 세기와 켬·끔을 즉시 반영', (WidgetTester tester) async {
    await _pumpPanel(tester, const EffectOptionPanel());
    expect(find.text('가장자리'), findsNothing);
    expect(
      find.byType(EditorOptionField, skipOffstage: false),
      findsNWidgets(7),
    );

    await tester.tap(_findOption('글로우', '약하게'));
    await tester.tap(_findOption('그림자', '강하게'));
    await tester.tap(_findOption('원근', '끔'));
    await tester.tap(_findOption('잔상', '약하게'));
    await tester.tap(_findOption('지면 페이드', '끔'));
    await tester.ensureVisible(_findOption('페이드', '착지 후'));
    await tester.pumpAndSettle();
    await tester.tap(_findOption('페이드', '착지 후'));
    await tester.ensureVisible(_findOption('공 표식', '켬'));
    await tester.pumpAndSettle();
    await tester.tap(_findOption('공 표식', '켬'));
    await tester.pumpAndSettle();

    final TrajectoryStyle style = _readEditorState(
      tester,
      EffectOptionPanel,
    ).style;
    expect(style.glowLevel, TrajectoryEffectLevel.soft);
    expect(style.shadowLevel, TrajectoryEffectLevel.strong);
    expect(style.depthLevel, TrajectoryEffectLevel.off);
    expect(style.streakLevel, TrajectoryEffectLevel.soft);
    expect(style.hasEdge, isFalse);
    expect(style.isGroundFadeEnabled, isFalse);
    expect(style.isFadeOutEnabled, isTrue);
    expect(style.hasBallMarker, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('영상 탭: 좌우 반전·전체 궤적 켬, 궤적 추가·삭제 없음, 저장 가능할 때만 영상 저장', (
    WidgetTester tester,
  ) async {
    await _pumpPanel(tester, const VideoOptionPanel());
    expect(find.text('영상 저장'), findsNothing);
    expect(find.text('자동 분석'), findsNothing);
    expect(find.text('궤적 삭제'), findsNothing);

    await tester.tap(_findOption('좌우 반전', '켬'));
    await tester.tap(_findOption('전체 궤적', '켬'));
    await tester.pumpAndSettle();

    final EditorState state = _readEditorState(tester, VideoOptionPanel);
    expect(state.isMirrored, isTrue);
    expect(state.isFullPathVisible, isTrue);
    expect(find.text('궤적 추가'), findsNothing);
    expect(find.text('궤적 삭제'), findsNothing);

    await _pumpPanel(tester, VideoOptionPanel(onExportPressed: () {}));
    await tester.pumpAndSettle();
    expect(find.text('영상 저장'), findsOneWidget);
  });

  testWidgets('재생 속도: 값 전체가 한 줄에 보이고 누르면 즉시 반영', (WidgetTester tester) async {
    await _pumpPanel(tester, const EditorPlaybackSpeedControl());
    expect(find.text('0.25x'), findsOneWidget);
    expect(find.text('0.5x'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);

    await tester.tap(find.text('0.25x'));
    await tester.pumpAndSettle();
    expect(
      _readEditorState(tester, EditorPlaybackSpeedControl).playbackSpeed,
      0.25,
    );
    await tester.tap(find.text('0.5x'));
    await tester.pumpAndSettle();
    expect(
      _readEditorState(tester, EditorPlaybackSpeedControl).playbackSpeed,
      0.5,
    );
    expect(EditorNotifier.playbackSpeeds, hasLength(3));
  });

  test('중계 2색 프리셋은 정점 색이 있고, 나머지 프리셋은 없다', () {
    final Iterable<TrajectoryPreset> duoPresets = trajectoryPresets.where(
      (TrajectoryPreset preset) => preset.style.peakColor != null,
    );
    expect(duoPresets, hasLength(1));
  });
}
