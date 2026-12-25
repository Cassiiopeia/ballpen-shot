import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 선 숨기기·보이기 (영상 영역 오른쪽 아래, 아래 판 바로 위): 숨긴 동안은 선택 상태(흰 고리)
class EditorTrajectoryVisibilityButton extends ConsumerWidget {
  const EditorTrajectoryVisibilityButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isTrajectoryVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isTrajectoryVisible),
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return BsIconButton(
      icon: isTrajectoryVisible
          ? Icons.visibility_outlined
          : Icons.visibility_off_outlined,
      semanticLabel: isTrajectoryVisible
          ? texts.editorHideLine
          : texts.editorShowLine,
      isSelected: !isTrajectoryVisible,
      onPressed: ref.read(editorProvider.notifier).toggleTrajectoryVisibility,
    );
  }
}
