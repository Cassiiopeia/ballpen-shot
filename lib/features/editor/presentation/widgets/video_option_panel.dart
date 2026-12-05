import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_style_option_field.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';

/// 영상 탭: 좌우 반전·전체 궤적(끔·켬), 영상 저장(주 버튼, 저장 가능할 때만 표시)
class VideoOptionPanel extends ConsumerWidget {
  const VideoOptionPanel({super.key, this.onExportPressed});

  // null: 영상 저장 불가 (웹, 영상 파일 경로 없음) > 영상 저장 버튼 숨김
  final VoidCallback? onExportPressed;

  static const String _mirrorLabel = '좌우 반전';
  static const String _fullPathLabel = '전체 궤적';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VoidCallback? onExportPressed = this.onExportPressed;
    return EditorOptionPanelScroll(
      children: <Widget>[
        EditorOptionPair(
          first: _buildMirrorField(ref),
          second: _buildFullPathField(ref),
        ),
        if (onExportPressed != null)
          EditorExportButton(onPressed: onExportPressed),
      ],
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
