import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/free_line_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_preset_thumbnail.dart';
import 'package:ballpen_shot/presentation/design/components/bs_peek_strip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_preview_card.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 선 모양 카드 줄 (화면과 무관): 현재 값(여러 값이 섞였으면 null) > 고른 프리셋
/// 잠긴 카드는 자물쇠, 누르면 onLockedPicked (값은 바꾸지 않음)
class TrajectoryPresetPicker extends StatelessWidget {
  const TrajectoryPresetPicker({
    super.key,
    required this.selectedPresetId,
    required this.onPicked,
    this.hasAllLineStyles = true,
    this.onLockedPicked,
    this.rowCount = 1,
    this.isFreeLabelShown = false,
  });

  final String? selectedPresetId;
  final bool hasAllLineStyles;
  final ValueChanged<TrajectoryPreset> onPicked;
  final ValueChanged<TrajectoryPreset>? onLockedPicked;
  // 편집 화면 1줄(영상 자리 유지), 설정·첫 실행·선 바꾸기 2줄
  final int rowCount;
  // 구역 제목이 없는 줄(편집 화면)은 무료 카드 이름 옆에 한마디
  final bool isFreeLabelShown;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final int selectedIndex = trajectoryPresets.indexWhere(
      (TrajectoryPreset preset) => preset.id == selectedPresetId,
    );
    return BsPeekStrip(
      itemCount: trajectoryPresets.length,
      itemHeight: BsSizes.presetCardHeight,
      rowCount: rowCount,
      selectedIndex: selectedIndex < 0 ? null : selectedIndex,
      itemBuilder: (BuildContext context, int index, double width) =>
          _buildCard(texts, index, width),
    );
  }

  Widget _buildCard(AppLocalizations texts, int index, double width) {
    final TrajectoryPreset preset = trajectoryPresets[index];
    final bool isLocked = !hasAllLineStyles && isLockedPreset(preset);
    return BsPreviewCard(
      label: texts.linePresetName(preset.id),
      width: width,
      positionLabel: texts.commonItemPosition(
        index + 1,
        trajectoryPresets.length,
      ),
      cardColor: BsColors.background,
      preview: TrajectoryPresetThumbnail(style: preset.style),
      isSelected: preset.id == selectedPresetId,
      isLocked: isLocked,
      freeLabel:
          isFreeLabelShown && !hasAllLineStyles && !isLockedPreset(preset)
          ? texts.proFreeHeader
          : null,
      onPressed: () =>
          isLocked ? onLockedPicked?.call(preset) : onPicked(preset),
    );
  }
}
