import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';

/// 켬·끔 옵션 타일: 값 문구는 켬(또는 enabledValueLabel)/끔, 켜져 있으면 선택 표시
class EditorToggleOptionTile extends StatelessWidget {
  const EditorToggleOptionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.isEnabled,
    required this.onPressed,
    this.enabledValueLabel = TrajectoryStyleOptions.onLabel,
  });

  final String label;
  final IconData icon;
  final bool isEnabled;
  final VoidCallback onPressed;
  final String enabledValueLabel;

  @override
  Widget build(BuildContext context) {
    return BsOptionTile(
      label: label,
      valueLabel: TrajectoryStyleOptions.toToggleLabel(
        isEnabled,
        enabledLabel: enabledValueLabel,
      ),
      icon: icon,
      isSelected: isEnabled,
      onPressed: onPressed,
    );
  }
}
