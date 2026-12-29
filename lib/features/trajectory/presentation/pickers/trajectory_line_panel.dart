import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_free_names.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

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
    required this.thicknessTitle,
    required this.tailTitle,
    this.isEmbedded = false,
  });

  // 다른 판 안에 넣을 때 (판 없이 내용만)
  final bool isEmbedded;

  // 구역 제목
  final String thicknessTitle;
  final String tailTitle;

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
    final AppLocalizations texts = AppLocalizations.of(context);
    return TrajectoryOptionPanel(
      title: thicknessTitle,
      isEmbedded: isEmbedded,
      freeName: isLocked ? TrajectoryFreeNames.thickness(texts) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TrajectorySegmentPicker<double>(
            options: TrajectorySegmentPicker.thicknessOptions(texts),
            selectedValue: thickness == null
                ? null
                : TrajectoryStyleOptions.toNearestThicknessStep(thickness),
            isLocked: isLocked,
            onPicked: onThicknessPicked,
            onLockedPicked: onLockedThicknessPicked,
          ),
          const SizedBox(height: BsSpacing.xl),
          TrajectoryOptionPanel.buildTitle(
            tailTitle,
            freeName: isLocked ? TrajectoryFreeNames.tail(texts) : null,
          ),
          const SizedBox(height: BsSpacing.md),
          TrajectorySegmentPicker<TrajectoryTail>(
            options: TrajectorySegmentPicker.tailOptions(texts),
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
