import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/analysis_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/color_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/effect_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/preset_option_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/video_option_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tab_bar.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 아래 도크: 선택한 탭의 옵션 패널(고정 높이) > 아래 탭 줄(이름 항상 표시)
/// 탭 6개: 분석(분석 못 하는 웹은 숨김), 재생, 프리셋, 색상, 효과, 영상. 패널은 페이드 + 살짝 밀려 들어옴
class EditorDock extends ConsumerWidget {
  const EditorDock({
    super.key,
    required this.playback,
    required this.canSaveDefaultStyle,
    this.onExportPressed,
  });

  final EditorPlayback playback;
  // false: 저장 불가 (웹) > 기본값 버튼 숨김
  final bool canSaveDefaultStyle;
  // null: 영상 저장 불가 > 영상 저장 버튼 숨김
  final VoidCallback? onExportPressed;

  // 탭 전환 시 새 패널이 밀려 들어오는 거리 (패널 폭 대비)
  static const Offset _enterSlideOffset = Offset(0.03, 0);

  static const BsTabItem<EditorTab> _analysisTab = BsTabItem<EditorTab>(
    value: EditorTab.analysis,
    label: '분석',
    icon: Icons.auto_fix_high_rounded,
  );

  static const List<BsTabItem<EditorTab>> _editTabs = <BsTabItem<EditorTab>>[
    BsTabItem<EditorTab>(
      value: EditorTab.playback,
      label: '재생',
      icon: Icons.slow_motion_video_rounded,
    ),
    BsTabItem<EditorTab>(
      value: EditorTab.preset,
      label: '프리셋',
      icon: Icons.gesture_rounded,
    ),
    BsTabItem<EditorTab>(
      value: EditorTab.color,
      label: '색상',
      icon: Icons.palette_outlined,
    ),
    BsTabItem<EditorTab>(
      value: EditorTab.effect,
      label: '효과',
      icon: Icons.auto_awesome_rounded,
    ),
    BsTabItem<EditorTab>(
      value: EditorTab.video,
      label: '영상',
      icon: Icons.movie_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorTab selectedTab = ref.watch(
      editorProvider.select((EditorState state) => state.selectedTab),
    );
    final bool isAutoTrackSupported = ref.watch(isAutoTrackSupportedProvider);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BsColors.surface,
        border: Border(
          top: BorderSide(
            color: BsColors.separatorLine,
            width: BsSizes.borderWidth,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: BsSizes.editorPanelHeight,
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
          BsTabBar<EditorTab>(
            tabs: <BsTabItem<EditorTab>>[
              if (isAutoTrackSupported) _analysisTab,
              ..._editTabs,
            ],
            selectedValue: selectedTab,
            onChanged: ref.read(editorProvider.notifier).selectTab,
          ),
        ],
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
    EditorTab.video => VideoOptionPanel(onExportPressed: onExportPressed),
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
