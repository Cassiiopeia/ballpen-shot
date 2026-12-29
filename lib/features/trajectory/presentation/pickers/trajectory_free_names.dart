import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 무료 선(첫 프리셋)의 값 이름: 잠긴 묶음 제목 옆에 씀
abstract final class TrajectoryFreeNames {
  static TrajectoryStyle get _freeStyle => trajectoryPresets.first.style;

  static String preset(AppLocalizations texts) =>
      texts.linePresetName(trajectoryPresets.first.id);

  static String thickness(AppLocalizations texts) {
    final double step = TrajectoryStyleOptions.toNearestThicknessStep(
      _freeStyle.thickness,
    );
    return TrajectorySegmentPicker.thicknessOptions(
      texts,
    ).firstWhere((option) => option.value == step).label;
  }

  static String tail(AppLocalizations texts) =>
      TrajectorySegmentPicker.tailOptions(
        texts,
      ).firstWhere((option) => option.value == _freeStyle.tail).label;
}
