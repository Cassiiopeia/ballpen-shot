import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_line_change.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_color_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_line_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_option_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_picker.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_style_panels.dart';

/// 선 바꾸기 아래쪽: 모양·색·두께·꼬리 (샷마다 값이 다르면 선택 표시를 비움)
class ShotLineOptions extends StatelessWidget {
  const ShotLineOptions({
    super.key,
    required this.change,
    required this.shots,
    required this.hasAllLineStyles,
    required this.onPicked,
    required this.onLockedPicked,
  });

  final ShotLineChange change;

  /// 바꾼 선을 입힌 샷 (선택 표시의 기준)
  final List<Shot> shots;
  final bool hasAllLineStyles;
  final ValueChanged<ShotLineChange> onPicked;
  final ValueChanged<ShotLineChange> onLockedPicked;

  /// 모든 샷이 같은 값이면 그 값, 섞였으면 null
  T? _findCommonValue<T>(T? Function(TrajectoryStyle style) read) {
    final Set<T?> values = <T?>{
      for (final Shot shot in shots) read(shot.content.style),
    };
    return values.length == 1 ? values.single : null;
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final TrajectoryStylePanelTexts panelTexts = TrajectoryStylePanelTexts.of(
      texts,
    );
    return ListView(
      padding: EdgeInsets.zero,
      children: <Widget>[
        TrajectoryOptionPanel(
          title: panelTexts.presetTitle,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: TrajectoryPresetPicker(
              selectedPresetId: _findCommonValue<String>(
                (TrajectoryStyle style) => trajectoryPresets
                    .where(
                      (TrajectoryPreset preset) => preset.isSameLook(style),
                    )
                    .firstOrNull
                    ?.id,
              ),
              hasAllLineStyles: hasAllLineStyles,
              toName: panelTexts.toPresetName,
              onPicked: (TrajectoryPreset preset) =>
                  onPicked(ShotLineChange.preset(preset)),
              onLockedPicked: (TrajectoryPreset preset) =>
                  onLockedPicked(ShotLineChange.preset(preset)),
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.md),
        TrajectoryOptionPanel(
          title: panelTexts.colorTitle,
          child: TrajectoryColorPicker(
            selectedColor: _findCommonValue<Color>(
              (TrajectoryStyle style) => style.color,
            ),
            onPicked: (Color color) => onPicked(change.withColor(color)),
          ),
        ),
        const SizedBox(height: BsSpacing.md),
        TrajectoryLinePanel(
          thicknessTitle: panelTexts.thicknessTitle,
          tailTitle: panelTexts.tailTitle,
          thicknessLabels: panelTexts.thicknessLabels,
          tailLabels: panelTexts.tailLabels,
          selectedThickness: _findCommonValue<double>(
            (TrajectoryStyle style) =>
                TrajectoryStyleOptions.toNearestThicknessStep(style.thickness),
          ),
          selectedTail: _findCommonValue<TrajectoryTail>(
            (TrajectoryStyle style) => style.tail,
          ),
          isLocked: !hasAllLineStyles,
          onThicknessPicked: (double thickness) =>
              onPicked(change.withThickness(thickness)),
          onTailPicked: (TrajectoryTail tail) =>
              onPicked(change.withTail(tail)),
          onLockedThicknessPicked: (double thickness) =>
              onLockedPicked(change.withThickness(thickness)),
          onLockedTailPicked: (TrajectoryTail tail) =>
              onLockedPicked(change.withTail(tail)),
        ),
      ],
    );
  }
}
