import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_swipe_down_dismiss.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/analysis_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/color_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/effect_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/preset_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/record_option_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 옵션 시트: 탭을 눌렀을 때만 아래 판 안에서 올라옴 (그만큼 영상 영역이 줄어 영상을 덮지 않음), 아래로 끌면 닫힘
/// 바탕 없음 (뒤 유리 판이 바탕), 높이는 탭 내용 높이만큼 (editorPanelMaxHeight·화면 30% 중 작은 값이 상한, 넘으면 패널 안 스크롤)
/// 탭을 바꾸면 높이가 부드럽게 바뀌고 줄어든 만큼 영상이 커짐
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
          ? BsSwipeDownDismiss(
              key: const ValueKey<String>('optionSheet'),
              onDismissed: ref.read(editorProvider.notifier).closeOptionSheet,
              child: _buildSheet(context, selectedTab),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  Widget _buildSheet(BuildContext context, EditorTab selectedTab) {
    final Duration duration = BsMotion.resolve(context, BsMotion.normal);
    // 내용 높이만큼 (빈 띠 없음), 상한을 넘는 탭만 패널 안 스크롤
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.min(
          BsSizes.editorPanelMaxHeight,
          MediaQuery.sizeOf(context).height *
              BsSizes.optionSheetMaxScreenFraction,
        ),
      ),
      child: BsAnimatedSize(
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: duration,
          switchInCurve: BsMotion.curve,
          switchOutCurve: BsMotion.curve,
          transitionBuilder: _buildPanelTransition,
          layoutBuilder: _layoutPanels,
          child: KeyedSubtree(
            key: ValueKey<EditorTab>(selectedTab),
            child: _buildPanel(selectedTab),
          ),
        ),
      ),
    );
  }

  /// 탭 전환 중 나가는 패널·들어오는 패널을 위 기준으로 겹침
  static Widget _layoutPanels(
    Widget? currentPanel,
    List<Widget> previousPanels,
  ) {
    return Stack(
      alignment: Alignment.topCenter,
      children: <Widget>[...previousPanels, ?currentPanel],
    );
  }

  Widget _buildPanel(EditorTab tab) => switch (tab) {
    EditorTab.analysis => AnalysisOptionPanel(
      videoDurationSeconds:
          playback.videoDuration.inMilliseconds /
          Duration.millisecondsPerSecond,
    ),
    EditorTab.preset => PresetOptionPanel(
      canSaveDefaultStyle: canSaveDefaultStyle,
    ),
    EditorTab.color => const ColorOptionPanel(),
    EditorTab.effect => const EffectOptionPanel(),
    EditorTab.record => RecordOptionPanel(playback: playback),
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
