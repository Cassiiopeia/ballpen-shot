import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 켬·끔 줄: 왼쪽 이름, 오른쪽 선택 표시 (줄 전체가 눌림 영역)
class DevToggleRow extends StatelessWidget {
  const DevToggleRow({
    super.key,
    required this.label,
    required this.isOn,
    required this.onChanged,
  });

  final String label;
  final bool isOn;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: label,
      isSelected: isOn,
      onPressed: () => onChanged(!isOn),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(label, style: BsTypography.body)),
          const SizedBox(width: BsSpacing.md),
          BsSelectionMark(isSelected: isOn),
        ],
      ),
    );
  }
}
