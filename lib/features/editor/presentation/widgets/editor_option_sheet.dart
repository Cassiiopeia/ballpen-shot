import 'dart:math' as math;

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
import 'package:ballpen_shot/features/editor/presentation/widgets/record_option_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 옵션 시트: 탭을 눌렀을 때만 아래에서 올라와 영상 위에 겹침 (영상 크기는 그대로)
/// 바탕 없음 (뒤 유리 판이 바탕), 높이는 내용만큼 (editorPanelMaxHeight·화면 35% 중 작은 값까지, 넘으면 패널 안 스크롤)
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
    final Duration duration = BsMotion.resolve(context, BsMotion.normal);
    final Widget panels = ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.min(
          BsSizes.editorPanelMaxHeight,
          MediaQuery.sizeOf(context).height *
              BsSizes.optionSheetMaxScreenFraction,
        ),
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
    );
    return KeyedSubtree(
      key: const ValueKey<String>('optionSheet'),
      // 동작 줄이기(시간 0)면 바로 바뀜 (AnimatedSize는 시간 0에서 배치 오류)
      child: duration == Duration.zero
          ? panels
          : AnimatedSize(
              duration: duration,
              curve: BsMotion.curve,
              alignment: Alignment.topCenter,
              child: panels,
            ),
    );
  }

  /// 탭 전환 중 나가는 패널·들어오는 패널을 위 기준으로 겹침 (높이 차이는 AnimatedSize가 맞춤)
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
    EditorTab.playback => const EditorPlaybackPanel(),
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
