import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/analysis_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/color_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/effect_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/preset_option_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_gradients.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 옵션 시트: 탭을 눌렀을 때만 아래에서 올라와 영상 위에 겹침 (영상 크기는 그대로)
/// 바탕은 위 경계가 흐린 반투명 그라데이션, 높이는 패널 높이 + 흐림 구간 (화면 35% 이하)
class EditorOptionSheet extends ConsumerWidget {
  const EditorOptionSheet({
    super.key,
    required this.playback,
    required this.canSaveDefaultStyle,
  });

  final EditorPlayback playback;
  // false: 저장 불가 (웹) > 기본값 버튼 숨김
  final bool canSaveDefaultStyle;

  // 탭 전환 시 새 패널이 밀려 들어오는 거리 (패널 폭 대비)
  static const Offset _enterSlideOffset = Offset(0.03, 0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (EditorTab selectedTab, bool isOptionSheetOpen) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.selectedTab, state.isOptionSheetOpen),
      ),
    );
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      transitionBuilder: (Widget sheet, Animation<double> animation) =>
          SizeTransition(
            sizeFactor: animation,
            axisAlignment: -1,
            child: FadeTransition(opacity: animation, child: sheet),
          ),
      child: isOptionSheetOpen
          ? _buildSheet(context, selectedTab)
          : const SizedBox(width: double.infinity),
    );
  }

  Widget _buildSheet(BuildContext context, EditorTab selectedTab) {
    final double maximumHeight =
        MediaQuery.sizeOf(context).height *
        BsSizes.optionSheetMaxScreenFraction;
    final double sheetHeight =
        (BsSizes.editorPanelHeight + BsSizes.optionSheetFadeHeight).clamp(
          0,
          maximumHeight,
        );
    return DecoratedBox(
      key: const ValueKey<String>('optionSheet'),
      decoration: BoxDecoration(
        gradient: BsGradients.optionSheet(
          fadeFraction: BsSizes.optionSheetFadeHeight / sheetHeight,
        ),
      ),
      child: SizedBox(
        height: sheetHeight,
        child: Padding(
          padding: const EdgeInsets.only(top: BsSizes.optionSheetFadeHeight),
          child: AnimatedSwitcher(
            duration: BsMotion.resolve(context, BsMotion.normal),
            switchInCurve: BsMotion.curve,
            switchOutCurve: BsMotion.curve,
            transitionBuilder: _buildPanelTransition,
            child: KeyedSubtree(
              key: ValueKey<EditorTab>(selectedTab),
              child: _buildPanel(selectedTab),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanel(EditorTab tab) => switch (tab) {
    EditorTab.analysis => AnalysisOptionPanel(
      videoDurationSeconds:
          playback.videoDuration.inMilliseconds /
          Duration.millisecondsPerSecond,
    ),
    EditorTab.playback => EditorPlaybackPanel(playback: playback),
    EditorTab.preset => PresetOptionPanel(
      canSaveDefaultStyle: canSaveDefaultStyle,
    ),
    EditorTab.color => const ColorOptionPanel(),
    EditorTab.effect => const EffectOptionPanel(),
  };

  Widget _buildPanelTransition(Widget panel, Animation<double> animation) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: _enterSlideOffset,
          end: Offset.zero,
        ).animate(animation),
        child: panel,
      ),
    );
  }
}
