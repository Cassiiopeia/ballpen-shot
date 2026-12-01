import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tool_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 도구 줄: 세로 버튼 5개, 같은 도구를 다시 누르면 옵션 띠 닫힘
class EditorToolRail extends ConsumerWidget {
  const EditorToolRail({super.key});

  /// 도구 > 버튼 아이콘과 이름
  static (IconData, String) _toIconAndLabel(EditorTool tool) => switch (tool) {
    EditorTool.preset => (Icons.gesture_rounded, '프리셋'),
    EditorTool.color => (Icons.palette_outlined, '색상'),
    EditorTool.line => (Icons.line_weight_rounded, '선'),
    EditorTool.effect => (Icons.auto_awesome_rounded, '효과'),
    EditorTool.video => (Icons.movie_outlined, '비디오'),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorTool? selectedTool = ref.watch(
      editorProvider.select((EditorState state) => state.selectedTool),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final EditorTool tool in EditorTool.values) ...<Widget>[
          if (tool != EditorTool.values.first)
            const SizedBox(height: BsSpacing.sm),
          _buildToolButton(tool, selectedTool, editorNotifier),
        ],
      ],
    );
  }

  Widget _buildToolButton(
    EditorTool tool,
    EditorTool? selectedTool,
    EditorNotifier editorNotifier,
  ) {
    final (IconData icon, String label) = _toIconAndLabel(tool);
    return BsToolButton(
      icon: icon,
      label: label,
      isSelected: tool == selectedTool,
      onPressed: () => editorNotifier.selectTool(tool),
    );
  }
}
