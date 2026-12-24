import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';

/// 값 하나 고르기 (화면과 무관): 현재 값(여러 값이 섞였으면 null) > 고른 값
/// 잠겨 있으면 다른 값을 눌러도 바꾸지 않고 onLockedPicked (자물쇠는 이름 옆에 화면이 붙임)
class TrajectorySegmentPicker<T extends Object> extends StatelessWidget {
  const TrajectorySegmentPicker({
    super.key,
    required this.options,
    required this.selectedValue,
    required this.isLocked,
    required this.onPicked,
    required this.onLockedPicked,
  });

  /// 두께 3단계
  static List<BsSegmentOption<double>> thicknessOptions() =>
      <BsSegmentOption<double>>[
        for (final double step in TrajectoryStyleOptions.thicknessSteps)
          BsSegmentOption<double>(
            label: TrajectoryStyleOptions.toThicknessLabel(step),
            value: step,
          ),
      ];

  /// 꼬리 길이
  static List<BsSegmentOption<TrajectoryTail>> tailOptions() =>
      <BsSegmentOption<TrajectoryTail>>[
        for (final TrajectoryTail tail in TrajectoryTail.values)
          BsSegmentOption<TrajectoryTail>(
            label: TrajectoryStyleOptions.toTailLabel(tail),
            value: tail,
          ),
      ];

  final List<BsSegmentOption<T>> options;
  final T? selectedValue;
  final bool isLocked;
  final ValueChanged<T> onPicked;
  final ValueChanged<T> onLockedPicked;

  @override
  Widget build(BuildContext context) {
    return BsSegmentedControl<T?>(
      options: <BsSegmentOption<T?>>[
        for (final BsSegmentOption<T> option in options)
          BsSegmentOption<T?>(
            label: option.label,
            value: option.value,
            icon: option.icon,
          ),
      ],
      selectedValue: selectedValue,
      onChanged: (T? picked) {
        if (picked == null || picked == selectedValue) return;
        isLocked ? onLockedPicked(picked) : onPicked(picked);
      },
    );
  }
}
