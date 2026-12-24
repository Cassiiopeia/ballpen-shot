import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/pro/presentation/locked_style_preview.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_color_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_picker.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_segment_picker.dart';
import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/trajectory_style_preview_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 새 영상의 선 고르기 화면 열기 (설정 선 묶음, PRO 구매 직후가 같이 씀)
Future<void> openTrajectoryDefaultStylePage(BuildContext context) =>
    Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        builder: (BuildContext context) => const TrajectoryDefaultStylePage(),
      ),
    );

/// 새 영상의 선 고르기: 위 미리보기(고정) + 아래 프리셋·색·두께·꼬리·자동 페이드, 누르면 바로 저장
/// 편집 화면 "기본값으로 사용"과 같은 값
class TrajectoryDefaultStylePage extends ConsumerWidget {
  const TrajectoryDefaultStylePage({super.key});

  static const String title = '새 영상의 선';
  static const String presetTitle = '선 모양';
  static const String colorTitle = '색';
  static const String thicknessTitle = '두께';
  static const String fadeTitle = '자동 페이드';
  static const String tailTitle = '꼬리';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 화면에 보이는 값 (무료는 투어 + 고른 색)
    final TrajectoryStyle shown = ref.watch(newVideoStyleProvider);
    // 저장하는 값 (무료에서 색만 바꿔도 저장해 둔 모양은 남음)
    final TrajectoryStyle saved =
        ref.watch(shotLibraryProvider).value?.defaultStyle ??
        trajectoryPresets.first.style;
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
                _TitledPanel(
                  title: colorTitle,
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
                _buildLinePanel(
                  shown,
                  isLocked: !hasAllLineStyles,
                  save: save,
                  previewLocked: previewLocked,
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
    return _TitledPanel(
      title: presetTitle,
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

  Widget _buildLinePanel(
    TrajectoryStyle shown, {
    required bool isLocked,
    required ValueChanged<TrajectoryStyle> save,
    required ValueChanged<TrajectoryStyle> previewLocked,
  }) {
    return _TitledPanel(
      title: thicknessTitle,
      isLocked: isLocked,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TrajectorySegmentPicker<double>(
            options: TrajectorySegmentPicker.thicknessOptions(),
            selectedValue: TrajectoryStyleOptions.toNearestThicknessStep(
              shown.thickness,
            ),
            isLocked: isLocked,
            onPicked: (double thickness) =>
                save(shown.copyWith(thickness: thickness)),
            onLockedPicked: (double thickness) =>
                previewLocked(shown.copyWith(thickness: thickness)),
          ),
          const SizedBox(height: BsSpacing.xl),
          _TitledPanel.buildTitle(tailTitle, isLocked: isLocked),
          const SizedBox(height: BsSpacing.md),
          TrajectorySegmentPicker<TrajectoryTail>(
            options: TrajectorySegmentPicker.tailOptions(),
            selectedValue: shown.tail,
            isLocked: isLocked,
            onPicked: (TrajectoryTail tail) => save(shown.copyWith(tail: tail)),
            onLockedPicked: (TrajectoryTail tail) =>
                previewLocked(shown.copyWith(tail: tail)),
          ),
        ],
      ),
    );
  }
}

/// 제목 + 내용 판
class _TitledPanel extends StatelessWidget {
  const _TitledPanel({
    required this.title,
    required this.child,
    this.isLocked = false,
  });

  final String title;
  final Widget child;
  final bool isLocked;

  /// 구역 제목 (잠긴 구역은 옆에 자물쇠)
  static Widget buildTitle(String title, {required bool isLocked}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(title, style: BsTypography.sectionTitle),
      if (isLocked) ...<Widget>[
        const SizedBox(width: BsSpacing.xs),
        const BsLockMark(),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    return BsPanel(
      padding: const EdgeInsets.all(BsSpacing.cardInset),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            buildTitle(title, isLocked: isLocked),
            const SizedBox(height: BsSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}
