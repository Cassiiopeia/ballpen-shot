import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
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
    this.thicknessTitle = TrajectoryOptionPanel.thicknessTitle,
    this.tailTitle = TrajectoryOptionPanel.tailTitle,
    this.thicknessLabels,
    this.tailLabels,
  });

  // 구역 제목, 선택지 이름 (null: 기본 이름, 순서는 값 순서)
  final String thicknessTitle;
  final String tailTitle;
  final List<String>? thicknessLabels;
  final List<String>? tailLabels;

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
      title: thicknessTitle,
      isLocked: isLocked,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TrajectorySegmentPicker<double>(
            options: _renamed(
              TrajectorySegmentPicker.thicknessOptions(),
              thicknessLabels,
            ),
            selectedValue: thickness == null
                ? null
                : TrajectoryStyleOptions.toNearestThicknessStep(thickness),
            isLocked: isLocked,
            onPicked: onThicknessPicked,
            onLockedPicked: onLockedThicknessPicked,
          ),
          const SizedBox(height: BsSpacing.xl),
          TrajectoryOptionPanel.buildTitle(tailTitle, isLocked: isLocked),
          const SizedBox(height: BsSpacing.md),
          TrajectorySegmentPicker<TrajectoryTail>(
            options: _renamed(
              TrajectorySegmentPicker.tailOptions(),
              tailLabels,
            ),
            selectedValue: selectedTail,
            isLocked: isLocked,
            onPicked: onTailPicked,
            onLockedPicked: onLockedTailPicked,
          ),
        ],
      ),
    );
  }

  /// 선택지 이름만 바꿈 (names null: 그대로)
  static List<BsSegmentOption<T>> _renamed<T>(
    List<BsSegmentOption<T>> options,
    List<String>? names,
  ) => <BsSegmentOption<T>>[
    for (final (int index, BsSegmentOption<T> option) in options.indexed)
      BsSegmentOption<T>(
        label: names?[index] ?? option.label,
        value: option.value,
        icon: option.icon,
      ),
  ];
}
