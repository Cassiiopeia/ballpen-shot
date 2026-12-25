import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tab_bar.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 아래 도크: 판 없이 탭 한 줄(아이콘 + 이름), 누르면 그 탭 옵션 시트 열기, 열린 탭을 다시 누르면 닫기
/// 탭 5개: 분석 방식(분석 못 하는 웹은 숨김), 선 모양, 색상, 효과, 기록(타석·타깃 표식) (영상 저장은 위 줄). 시트가 닫혀 있으면 선택 표시 없음
class EditorDock extends ConsumerWidget {
  const EditorDock({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (EditorTab selectedTab, bool isOptionSheetOpen) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.selectedTab, state.isOptionSheetOpen),
      ),
    );
    final bool isAutoTrackSupported = ref.watch(isAutoTrackSupportedProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    return BsTabBar<EditorTab>(
      tabs: <BsTabItem<EditorTab>>[
        if (isAutoTrackSupported)
          BsTabItem<EditorTab>(
            value: EditorTab.analysis,
            label: texts.analysisTitle,
            icon: Icons.auto_fix_high_rounded,
          ),
        BsTabItem<EditorTab>(
          value: EditorTab.preset,
          label: texts.lineStylePresetTitle,
          icon: Icons.gesture_rounded,
        ),
        BsTabItem<EditorTab>(
          value: EditorTab.color,
          label: texts.editorColorTab,
          icon: Icons.palette_outlined,
        ),
        BsTabItem<EditorTab>(
          value: EditorTab.effect,
          label: texts.editorEffectTab,
          icon: Icons.auto_awesome_rounded,
        ),
        BsTabItem<EditorTab>(
          value: EditorTab.record,
          label: texts.editorRecordTab,
          icon: Icons.flag_outlined,
        ),
      ],
      selectedValue: isOptionSheetOpen ? selectedTab : null,
      onChanged: ref.read(editorProvider.notifier).toggleOptionSheet,
    );
  }
}
