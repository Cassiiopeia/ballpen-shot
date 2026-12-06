import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';

/// 보기 옵션 두 칸: 좌우 반전, 전체 궤적 (각각 끔·켬)
class EditorViewOptionPair extends ConsumerWidget {
  const EditorViewOptionPair({super.key});

  static const String _mirrorLabel = '좌우 반전';
  static const String _fullPathLabel = '전체 궤적';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EditorOptionPair(
      first: _buildMirrorField(ref),
      second: _buildFullPathField(ref),
    );
  }

  Widget _buildMirrorField(WidgetRef ref) {
    final bool isMirrored = ref.watch(
      editorProvider.select((EditorState state) => state.isMirrored),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return EditorOptionField(
      label: _mirrorLabel,
      child: BsSegmentedControl<bool>(
        options: EditorStyleOptionField.toggleOptions(),
        selectedValue: isMirrored,
        onChanged: (bool isEnabled) {
          if (isEnabled != isMirrored) editorNotifier.toggleMirror();
        },
      ),
    );
  }

  Widget _buildFullPathField(WidgetRef ref) {
    final bool isFullPathVisible = ref.watch(
      editorProvider.select((EditorState state) => state.isFullPathVisible),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return EditorOptionField(
      label: _fullPathLabel,
      child: BsSegmentedControl<bool>(
        options: EditorStyleOptionField.toggleOptions(),
        selectedValue: isFullPathVisible,
        onChanged: (bool isEnabled) {
          if (isEnabled != isFullPathVisible) editorNotifier.toggleFullPath();
        },
      ),
    );
  }
}
