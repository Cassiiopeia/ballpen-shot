import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/device_optimization_notifier.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_row.dart';
import 'package:ballpen_shot/features/library/application/auto_trim_setting.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_custom_settings_section.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_step_slider.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// "분석 방식" 구역: 프리셋 3단계 슬라이더 + 고른 단계 설명 판 + 직접 설정 토글(켜면 3항목)
class SettingsAnalysisSection extends ConsumerWidget {
  const SettingsAnalysisSection({super.key});

  // 예상 시간 기준 영상 길이 (초, 1분)
  static const double _referenceVideoSeconds = 60;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final AnalysisMethodSelection selection = ref.watch(
      analysisMethodSelectionProvider,
    );
    final AnalysisMethodSelectionNotifier notifier = ref.read(
      analysisMethodSelectionProvider.notifier,
    );
    final bool isAutoTrimEnabled =
        ref.watch(autoTrimSettingProvider).value ?? true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSectionLabel(texts.analysisTitle),
        BsCardGroup(
          radius: BsRadius.cardLarge,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(BsSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  BsStepSlider<AnalysisAccuracyMode>(
                    options: <BsSegmentOption<AnalysisAccuracyMode>>[
                      for (final AnalysisAccuracyMode mode
                          in AnalysisAccuracyMode.values)
                        BsSegmentOption<AnalysisAccuracyMode>(
                          label: AnalysisMethodLabels.toModeLabel(texts, mode),
                          value: mode,
                        ),
                    ],
                    selectedValue: selection.presetMode,
                    onChanged: notifier.selectMode,
                  ),
                  const SizedBox(height: BsSpacing.md),
                  _buildDescription(texts, ref, selection),
                ],
              ),
            ),
            BsListRow(
              icon: BsRowIcons.autoTrim,
              title: texts.settingsAutoTrim,
              trailing: BsSwitch(isOn: isAutoTrimEnabled),
              isToggledOn: isAutoTrimEnabled,
              haptic: BsHaptics.light,
              onPressed: () => ref
                  .read(autoTrimSettingProvider.notifier)
                  .setEnabled(isEnabled: !isAutoTrimEnabled),
            ),
            // 비교할 가속 장치가 없는 휴대폰은 최적화한 적이 없으므로 줄을 숨김
            if (ref.watch(hasDeviceOptimizationCandidateProvider))
              const DeviceTuningRow(),
            BsAnimatedSize(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  BsListRow(
                    icon: BsRowIcons.customAnalysis,
                    title: texts.analysisCustom,
                    trailing: BsSwitch(isOn: selection.isCustom),
                    isToggledOn: selection.isCustom,
                    haptic: BsHaptics.light,
                    onPressed: () => selection.isCustom
                        ? notifier.selectMode(selection.representativeMode)
                        : notifier.selectCustom(),
                  ),
                  if (selection.isCustom)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BsSpacing.cardInset,
                      ),
                      child: AnalysisCustomSettingsSection(
                        settings: selection.customSettings,
                        onChanged: notifier.updateCustomSettings,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 설명 판: 하는 일(직접 설정이면 이름) + 1분 영상 예상 시간 (근거가 없으면 시간 줄 없음)
  Widget _buildDescription(
    AppLocalizations texts,
    WidgetRef ref,
    AnalysisMethodSelection selection,
  ) {
    final AnalysisAccuracyMode? mode = selection.presetMode;
    final AnalysisMethodSettings settings = selection.effectiveSettings;
    final AnalysisDurationEstimate? estimate =
        AnalysisDurationEstimator.estimate(
          methodSettings: settings,
          videoDurationSeconds: _referenceVideoSeconds,
          recordedSecondsPerVideoSecond:
              ref.watch(analysisSpeedRecordProvider)[settings.resultKey] ??
              const <double>[],
        );
    return BsPanel(
      style: BsSurfaceStyle.raised,
      radius: BsRadius.inner,
      padding: const EdgeInsets.all(BsSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // 고른 단계 이름은 바로 위 슬라이더에 있어 되풀이하지 않음
          if (mode == null)
            Text(texts.analysisCustom, style: BsTypography.sectionTitle)
          else
            BsWordText(
              AnalysisMethodLabels.toModeDescription(texts, mode),
              style: BsTypography.body.copyWith(color: BsColors.textSecondary),
            ),
          if (estimate != null) ...<Widget>[
            const SizedBox(height: BsSpacing.md),
            Text(
              '${AnalysisMethodLabels.formatReferenceVideo(texts, _referenceVideoSeconds)} '
              '${AnalysisMethodLabels.formatEstimate(texts, estimate)}',
              style: BsTypography.label,
            ),
          ],
        ],
      ),
    );
  }
}
