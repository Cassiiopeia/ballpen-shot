import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_row.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_preset_thumbnail.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// 프리셋 패널: 프리셋별 미리보기 타일, 누르면 스타일 전체 적용
class PresetOptionPanel extends ConsumerWidget {
  const PresetOptionPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? selectedPresetId = ref.watch(
      editorProvider.select((EditorState state) => state.selectedPresetId),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    return EditorOptionRow(
      isScrollable: true,
      children: <Widget>[
        for (final TrajectoryPreset preset in trajectoryPresets)
          BsOptionTile(
            label: preset.name,
            preview: _buildPreview(preset),
            isSelected: preset.id == selectedPresetId,
            onPressed: () => editorNotifier.applyPreset(preset),
          ),
      ],
    );
  }

  /// 밝은 선택 바탕에서도 흰 선이 보이도록 어두운 바탕 위에 그림
  Widget _buildPreview(TrajectoryPreset preset) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.sm),
      child: ColoredBox(
        color: BsColors.background,
        child: TrajectoryPresetThumbnail(style: preset.style),
      ),
    );
  }
}
