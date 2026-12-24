import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/pro/presentation/locked_style_preview.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_color_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_line_panel.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_option_panel.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/application/shot_line_request_provider.dart';
import 'package:ballpen_shot/features/library/domain/shot_line_change.dart';
import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/trajectory_style_preview_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 새 영상의 선 고르기: 위 미리보기(고정) + 아래 프리셋·색·두께·꼬리·자동 페이드·기존 샷에도 적용, 누르면 바로 저장
/// 편집 화면 "기본값으로 사용"과 같은 값
class TrajectoryDefaultStylePage extends ConsumerWidget {
  const TrajectoryDefaultStylePage({super.key});

  static const String title = '새 영상의 선';
  static const String fadeTitle = '자동 페이드';
  static const String applyToShotsTitle = '기존 샷에도 적용';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 화면에 보이는 값 (무료는 투어 + 고른 색)
    final TrajectoryStyle shown = ref.watch(newVideoStyleProvider);
    // 저장하는 값 (무료에서 색만 바꿔도 저장해 둔 모양은 남음)
    final TrajectoryStyle saved =
        ref.watch(shotLibraryProvider).value?.defaultStyle ??
        trajectoryPresets.first.style;
    final bool hasShots = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) =>
            library.value?.shots.isNotEmpty ?? false,
      ),
    );
    final bool hasAllLineStyles = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllLineStyles,
      ),
    );
    void save(TrajectoryStyle changed) =>
        ref.read(shotLibraryProvider.notifier).saveDefaultStyle(changed);
    void previewLocked(TrajectoryStyle changed) => unawaited(
      showLockedStylePreview(
        context,
        ref,
        preview: changed,
        onUnlocked: () => save(changed),
      ),
    );
    return SettingsScreenScaffold(
      title: title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
            child: TrajectoryStylePreviewCanvas(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(BsSpacing.screenEdge),
              children: <Widget>[
                _buildPresetPanel(
                  shown,
                  hasAllLineStyles,
                  onPicked: (TrajectoryPreset preset) =>
                      save(preset.styleKeepingUserChoices(saved)),
                  onLockedPicked: (TrajectoryPreset preset) =>
                      previewLocked(preset.styleKeepingUserChoices(saved)),
                ),
                const SizedBox(height: BsSpacing.md),
                TrajectoryOptionPanel(
                  title: TrajectoryOptionPanel.colorTitle,
                  child: TrajectoryColorPicker(
                    selectedColor: shown.color,
                    onPicked: (Color color) => save(
                      TrajectoryStyleOptions.withColor(
                        saved,
                        color,
                        BsColors.trajectoryPalette,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: BsSpacing.md),
                TrajectoryLinePanel(
                  selectedThickness: shown.thickness,
                  selectedTail: shown.tail,
                  isLocked: !hasAllLineStyles,
                  onThicknessPicked: (double thickness) =>
                      save(shown.copyWith(thickness: thickness)),
                  onLockedThicknessPicked: (double thickness) =>
                      previewLocked(shown.copyWith(thickness: thickness)),
                  onTailPicked: (TrajectoryTail tail) =>
                      save(shown.copyWith(tail: tail)),
                  onLockedTailPicked: (TrajectoryTail tail) =>
                      previewLocked(shown.copyWith(tail: tail)),
                ),
                const SizedBox(height: BsSpacing.md),
                BsPanel(
                  child: BsListRow(
                    title: fadeTitle,
                    description: '착지 후 선이 서서히 사라져요',
                    trailing: hasAllLineStyles
                        ? BsSwitch(isOn: shown.isFadeOutEnabled)
                        : const BsLockMark(),
                    isToggledOn: shown.isFadeOutEnabled,
                    onPressed: () {
                      final TrajectoryStyle changed = shown.copyWith(
                        isFadeOutEnabled: !shown.isFadeOutEnabled,
                      );
                      hasAllLineStyles ? save(changed) : previewLocked(changed);
                    },
                  ),
                ),
                if (hasShots) ...<Widget>[
                  const SizedBox(height: BsSpacing.md),
                  BsPanel(
                    child: BsListRow(
                      title: applyToShotsTitle,
                      onPressed: () => _onApplyToShotsPressed(context, ref),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetPanel(
    TrajectoryStyle shown,
    bool hasAllLineStyles, {
    required ValueChanged<TrajectoryPreset> onPicked,
    required ValueChanged<TrajectoryPreset> onLockedPicked,
  }) {
    final String? selectedPresetId = trajectoryPresets
        .where((TrajectoryPreset preset) => preset.isSameLook(shown))
        .firstOrNull
        ?.id;
    return TrajectoryOptionPanel(
      title: TrajectoryOptionPanel.presetTitle,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: TrajectoryPresetPicker(
          selectedPresetId: selectedPresetId,
          hasAllLineStyles: hasAllLineStyles,
          onPicked: onPicked,
          onLockedPicked: onLockedPicked,
        ),
      ),
    );
  }

  /// 저장한 새 영상의 선을 보관함 선택 모드로 넘김 (무료는 색만) > 설정을 닫음
  void _onApplyToShotsPressed(BuildContext context, WidgetRef ref) {
    final TrajectoryStyle saved = ref.read(newVideoStyleProvider);
    final TrajectoryPreset? preset = trajectoryPresets
        .where((TrajectoryPreset preset) => preset.isSameLook(saved))
        .firstOrNull;
    ref
        .read(shotLineRequestProvider.notifier)
        .request(
          ref.read(featureAccessProvider).hasAllLineStyles
              ? ShotLineChange(shape: saved, presetId: preset?.id)
              : ShotLineChange(color: saved.color),
        );
    Navigator.of(context).popUntil((Route<void> route) => route.isFirst);
  }
}
