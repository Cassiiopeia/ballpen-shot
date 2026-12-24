import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 두께·꼬리 구역 (화면과 무관): 현재 값(섞였으면 null) > 고른 값, 잠겨 있으면 onLocked...
class TrajectoryLinePanel extends StatelessWidget {
  const TrajectoryLinePanel({
    super.key,
    required this.selectedThickness,
    required this.selectedTail,
    required this.isLocked,
    required this.onThicknessPicked,
    required this.onTailPicked,
    required this.onLockedThicknessPicked,
    required this.onLockedTailPicked,
  });

  final double? selectedThickness;
  final TrajectoryTail? selectedTail;
  final bool isLocked;
  final ValueChanged<double> onThicknessPicked;
  final ValueChanged<TrajectoryTail> onTailPicked;
  final ValueChanged<double> onLockedThicknessPicked;
  final ValueChanged<TrajectoryTail> onLockedTailPicked;

  @override
  Widget build(BuildContext context) {
    final double? thickness = selectedThickness;
    return TrajectoryOptionPanel(
      title: TrajectoryOptionPanel.thicknessTitle,
      isLocked: isLocked,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TrajectorySegmentPicker<double>(
            options: TrajectorySegmentPicker.thicknessOptions(),
            selectedValue: thickness == null
                ? null
                : TrajectoryStyleOptions.toNearestThicknessStep(thickness),
            isLocked: isLocked,
            onPicked: onThicknessPicked,
            onLockedPicked: onLockedThicknessPicked,
          ),
          const SizedBox(height: BsSpacing.xl),
          TrajectoryOptionPanel.buildTitle(
            TrajectoryOptionPanel.tailTitle,
            isLocked: isLocked,
          ),
          const SizedBox(height: BsSpacing.md),
          TrajectorySegmentPicker<TrajectoryTail>(
            options: TrajectorySegmentPicker.tailOptions(),
            selectedValue: selectedTail,
            isLocked: isLocked,
            onPicked: onTailPicked,
            onLockedPicked: onLockedTailPicked,
          ),
        ],
      ),
    );
  }
}
