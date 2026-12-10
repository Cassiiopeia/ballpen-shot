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
/// 바탕 없음 (뒤 유리 판이 바탕), 높이는 지금 탭 내용만큼 (빈 공간 없이), 최소 editorPanelMinHeight · 최대 editorPanelMaxHeight·화면 30% 중 작은 값 (넘으면 패널 안 스크롤)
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
    final double maximumHeight = math.min(
      BsSizes.editorPanelMaxHeight,
      MediaQuery.sizeOf(context).height * BsSizes.optionSheetMaxScreenFraction,
    );
    // 높이 변화는 이어서 움직임 (영상 크기가 한 번에 뜨지 않게)
    return BsAnimatedSize(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: math.min(BsSizes.editorPanelMinHeight, maximumHeight),
          maxHeight: maximumHeight,
        ),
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

  /// 탭 전환 중 나가는 패널·들어오는 패널을 위 기준으로 겹침 (높이는 들어오는 패널만 따름)
  static Widget _layoutPanels(
    Widget? currentPanel,
    List<Widget> previousPanels,
  ) {
    return Stack(
      alignment: Alignment.topCenter,
      children: <Widget>[
        for (final Widget previousPanel in previousPanels)
          Positioned(top: 0, left: 0, right: 0, child: previousPanel),
        ?currentPanel,
      ],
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
