import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';

/// "진단 정보 포함" 토글 줄: 판 안의 문구 + 토글, 줄 전체가 눌림 영역
class FeedbackDiagnosticsToggle extends StatelessWidget {
  const FeedbackDiagnosticsToggle({
    super.key,
    required this.isChecked,
    required this.onChanged,
  });

  final bool isChecked;
  final ValueChanged<bool> onChanged;

  static const String label = '진단 정보 포함';

  @override
  Widget build(BuildContext context) {
    return BsCardGroup(
      children: <Widget>[
        BsListRow(
          icon: BsRowIcons.diagnostics,
          title: label,
          isToggledOn: isChecked,
          haptic: BsHaptics.selection,
          onPressed: () => onChanged(!isChecked),
          trailing: BsSwitch(isOn: isChecked),
        ),
      ],
    );
  }
}
