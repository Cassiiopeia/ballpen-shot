import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/trajectory_style_preview_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_preset_thumbnail.dart';
import 'package:ballpen_shot/presentation/design/components/bs_color_swatch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_preview_card.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 새 영상의 선 고르기: 위 미리보기(고정) + 아래 프리셋·색·두께·꼬리·자동 페이드, 누르면 바로 저장
/// 편집 화면 "기본값으로 사용"과 같은 값
class TrajectoryDefaultStylePage extends ConsumerWidget {
  const TrajectoryDefaultStylePage({super.key});

  static const String title = '새 영상의 선';
  static const String presetTitle = '프리셋';
  static const String colorTitle = '색';
  static const String thicknessTitle = '두께';
  static const String fadeTitle = '자동 페이드';
  static const String tailTitle = '꼬리';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrajectoryStyle style = ref.watch(defaultTrajectoryStyleProvider);
    void save(TrajectoryStyle changed) =>
        ref.read(shotLibraryProvider.notifier).saveDefaultStyle(changed);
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
                _buildPresetPanel(style, save),
                const SizedBox(height: BsSpacing.md),
                _buildColorPanel(style, save),
                const SizedBox(height: BsSpacing.md),
                _buildLinePanel(style, save),
                const SizedBox(height: BsSpacing.md),
                BsPanel(
                  child: BsListRow(
                    title: fadeTitle,
                    description: '착지 후 선이 서서히 사라져요',
                    trailing: BsSwitch(isOn: style.isFadeOutEnabled),
                    isToggledOn: style.isFadeOutEnabled,
                    onPressed: () => save(
                      style.copyWith(isFadeOutEnabled: !style.isFadeOutEnabled),
                    ),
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
    TrajectoryStyle style,
    ValueChanged<TrajectoryStyle> save,
  ) {
    // 프리셋에 포함된 페이드가 사용자의 새 영상 설정을 바꾸지 않도록 분리
    TrajectoryStyle applyPreset(TrajectoryPreset preset) =>
        preset.style.copyWith(isFadeOutEnabled: style.isFadeOutEnabled);
    return _TitledPanel(
      title: presetTitle,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: <Widget>[
            for (final TrajectoryPreset preset in trajectoryPresets)
              Padding(
                padding: const EdgeInsets.only(right: BsSpacing.sm),
                child: BsPreviewCard(
                  label: preset.name,
                  preview: ColoredBox(
                    color: BsColors.background,
                    child: TrajectoryPresetThumbnail(style: preset.style),
                  ),
                  isSelected: applyPreset(preset) == style,
                  onPressed: () => save(applyPreset(preset)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildColorPanel(
    TrajectoryStyle style,
    ValueChanged<TrajectoryStyle> save,
  ) {
    return _TitledPanel(
      title: colorTitle,
      child: Wrap(
        spacing: BsSpacing.md,
        runSpacing: BsSpacing.md,
        children: <Widget>[
          for (final (int index, Color color)
              in BsColors.trajectoryPalette.indexed)
            BsColorSwatch(
              color: color,
              semanticLabel: BsColors.trajectoryPaletteNames[index],
              isSelected: style.color == color,
              onPressed: () => save(
                TrajectoryStyleOptions.withColor(
                  style,
                  color,
                  BsColors.trajectoryPalette,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLinePanel(
    TrajectoryStyle style,
    ValueChanged<TrajectoryStyle> save,
  ) {
    return _TitledPanel(
      title: thicknessTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          BsSegmentedControl<double>(
            options: <BsSegmentOption<double>>[
              for (final double step in TrajectoryStyleOptions.thicknessSteps)
                BsSegmentOption<double>(
                  label: TrajectoryStyleOptions.toThicknessLabel(step),
                  value: step,
                ),
            ],
            selectedValue: TrajectoryStyleOptions.toNearestThicknessStep(
              style.thickness,
            ),
            onChanged: (double thickness) =>
                save(style.copyWith(thickness: thickness)),
          ),
          const SizedBox(height: BsSpacing.xl),
          const Text(tailTitle, style: BsTypography.sectionTitle),
          const SizedBox(height: BsSpacing.md),
          BsSegmentedControl<TrajectoryTail>(
            options: <BsSegmentOption<TrajectoryTail>>[
              for (final TrajectoryTail tail in TrajectoryTail.values)
                BsSegmentOption<TrajectoryTail>(
                  label: TrajectoryStyleOptions.toTailLabel(tail),
                  value: tail,
                ),
            ],
            selectedValue: style.tail,
            onChanged: (TrajectoryTail tail) =>
                save(style.copyWith(tail: tail)),
          ),
        ],
      ),
    );
  }
}

/// 제목 + 내용 판
class _TitledPanel extends StatelessWidget {
  const _TitledPanel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BsPanel(
      padding: const EdgeInsets.all(BsSpacing.cardInset),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: BsTypography.sectionTitle),
            const SizedBox(height: BsSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}
