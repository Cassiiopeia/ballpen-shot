import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// "진단 정보와 함께 보내기" 체크 줄: 선택 표시 + 문구, 줄 전체가 눌림 영역
class FeedbackDiagnosticsToggle extends StatelessWidget {
  const FeedbackDiagnosticsToggle({
    super.key,
    required this.isChecked,
    required this.onChanged,
  });

  final bool isChecked;
  final ValueChanged<bool> onChanged;

  static const String label = '진단 정보와 함께 보내기';

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: label,
      isSelected: isChecked,
      onPressed: () => onChanged(!isChecked),
      child: Row(
        children: <Widget>[
          BsSelectionMark(isSelected: isChecked),
          const SizedBox(width: BsSpacing.md),
          const Expanded(child: Text(label, style: BsTypography.body)),
        ],
      ),
    );
  }
}
