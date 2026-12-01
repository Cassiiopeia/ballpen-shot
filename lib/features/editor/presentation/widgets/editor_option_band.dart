import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/color_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/effect_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/line_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/preset_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/video_option_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 옵션 띠: 선택한 도구의 패널 표시, 도구 전환은 페이드+슬라이드, 닫힘은 높이 축소
class EditorOptionBand extends ConsumerWidget {
  const EditorOptionBand({super.key});

  // 도구 전환 시 새 패널이 밀려 들어오는 거리 (패널 폭 대비)
  static const Offset _enterSlideOffset = Offset(0.04, 0);

  static Widget _toPanel(EditorTool tool) => switch (tool) {
    EditorTool.preset => const PresetOptionPanel(),
    EditorTool.color => const ColorOptionPanel(),
    EditorTool.line => const LineOptionPanel(),
    EditorTool.effect => const EffectOptionPanel(),
    EditorTool.video => const VideoOptionPanel(),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorTool? selectedTool = ref.watch(
      editorProvider.select((EditorState state) => state.selectedTool),
    );
    return AnimatedSize(
      duration: BsMotion.normal,
      curve: BsMotion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: BsMotion.fast,
        child: selectedTool == null
            ? const SizedBox(width: double.infinity)
            : _buildBand(selectedTool),
      ),
    );
  }

  Widget _buildBand(EditorTool selectedTool) {
    return Padding(
      padding: const EdgeInsets.only(
        left: BsSpacing.screenEdge,
        right: BsSpacing.screenEdge,
        bottom: BsSpacing.sm,
      ),
      child: BsGlassPanel(
        child: SizedBox(
          height: BsSizes.optionBandHeight,
          child: AnimatedSwitcher(
            duration: BsMotion.normal,
            switchInCurve: BsMotion.curve,
            switchOutCurve: BsMotion.curve,
            transitionBuilder: _buildPanelTransition,
            child: KeyedSubtree(
              key: ValueKey<EditorTool>(selectedTool),
              child: _toPanel(selectedTool),
            ),
          ),
        ),
      ),
    );
  }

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
