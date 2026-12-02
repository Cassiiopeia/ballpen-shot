import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';

/// 켬·끔 옵션 타일: 값 문구는 켬/끔, 켜져 있으면 선택 표시
class EditorToggleOptionTile extends StatelessWidget {
  const EditorToggleOptionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.isEnabled,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool isEnabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BsOptionTile(
      label: label,
      valueLabel: TrajectoryStyleOptions.toToggleLabel(isEnabled),
      icon: icon,
      isSelected: isEnabled,
      onPressed: onPressed,
    );
  }
}
