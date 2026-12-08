import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_custom_settings_section.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 방식 고르기 (편집 화면 분석 탭·설정 화면 공통): 같은 폭 카드 4개 가로 한 줄(프리셋 3 + 직접 설정), 카드마다 이름 + 예상 시간
/// 직접 설정 3항목: onCustomSettingsPressed 가 있으면 그 콜백(편집 화면 시트), 없으면 카드 줄 아래 펼침(설정 화면). 누르면 바로 저장
class AnalysisMethodPicker extends ConsumerWidget {
  const AnalysisMethodPicker({
    super.key,
    required this.referenceVideoSeconds,
    this.horizontalPadding = 0,
    this.onCustomSettingsPressed,
  });

  // 예상 시간 기준 영상 길이 (편집 화면은 지금 영상, 설정은 기준 길이)
  final double referenceVideoSeconds;
  // 줄 좌우 여백 (설정 줄 안쪽 여백과 맞출 때)
  final double horizontalPadding;
  // null: 직접 설정 3항목을 카드 줄 아래 펼침
  final VoidCallback? onCustomSettingsPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisMethodSelection selection = ref.watch(
      analysisMethodSelectionProvider,
    );
    final Map<String, List<double>> recordsByMethod = ref.watch(
      analysisSpeedRecordProvider,
    );
    final AnalysisMethodSelectionNotifier notifier = ref.read(
      analysisMethodSelectionProvider.notifier,
    );
    String estimateOf(AnalysisMethodSettings settings) =>
        AnalysisMethodLabels.formatEstimate(
          AnalysisDurationEstimator.estimate(
            methodSettings: settings,
            videoDurationSeconds: referenceVideoSeconds,
            recordedSecondsPerVideoSecond:
                recordsByMethod[settings.resultKey] ?? const <double>[],
          ),
        );
    final VoidCallback? onCustomSettingsPressed = this.onCustomSettingsPressed;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              for (final AnalysisAccuracyMode mode
                  in AnalysisAccuracyMode.values) ...<Widget>[
                Expanded(
                  child: AnalysisMethodCard(
                    label: AnalysisMethodLabels.toModeLabel(mode),
                    estimateLabel: estimateOf(
                      AnalysisMethodSettings.fromPreset(mode),
                    ),
                    isSelected: selection.presetMode == mode,
                    onPressed: () => notifier.selectMode(mode),
                  ),
                ),
                const SizedBox(width: BsSpacing.sm),
              ],
              Expanded(
                child: AnalysisMethodCard(
                  label: AnalysisMethodLabels.customTitle,
                  estimateLabel: estimateOf(selection.customSettings),
                  isSelected: selection.isCustom,
                  onPressed: () {
                    notifier.selectCustom();
                    onCustomSettingsPressed?.call();
                  },
                ),
              ),
            ],
          ),
          if (selection.isCustom && onCustomSettingsPressed == null)
            AnalysisCustomSettingsSection(
              settings: selection.customSettings,
              onChanged: notifier.updateCustomSettings,
            ),
        ],
      ),
    );
  }
}

/// 방식 카드 한 칸: 이름(두 줄까지) > 예상 시간, 선택하면 흰 고리
class AnalysisMethodCard extends StatelessWidget {
  const AnalysisMethodCard({
    super.key,
    required this.label,
    required this.estimateLabel,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final String estimateLabel;
  final bool isSelected;
  final VoidCallback onPressed;

  static const double _labelLineHeight = 1.1;

  // 이름 최대 줄 수 (낱말마다 한 줄)
  static const int _labelMaxLines = 2;

  /// 카드에 쓰는 이름: 낱말마다 줄바꿈 ("가장 정확하게" > "가장 / 정확하게", 글자 중간에서 끊기지 않게)
  static String toDisplayLabel(String label) => label.replaceAll(' ', '\n');

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: label,
      semanticValue: estimateLabel,
      isSelected: isSelected,
      haptic: BsHaptics.selection,
      onPressed: onPressed,
      child: AnimatedContainer(
        duration: BsMotion.resolve(context, BsMotion.normal),
        curve: BsMotion.curve,
        width: double.infinity,
        height: BsSizes.analysisMethodCardHeight,
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
        decoration: BoxDecoration(
          color: BsColors.raised,
          borderRadius: BorderRadius.circular(BsRadius.inner),
          border: Border.all(
            color: isSelected ? BsColors.selectionRing : BsColors.transparent,
            width: BsSizes.selectionMarkStrokeWidth,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            // 큰 글자·좁은 화면에서는 줄임표 대신 글자를 줄임
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                toDisplayLabel(label),
                maxLines: _labelMaxLines,
                textAlign: TextAlign.center,
                // 두 줄 이름 + 예상 시간이 카드 높이에 들어가게 줄 간격을 좁힘
                style: BsTypography.label.copyWith(
                  height: _labelLineHeight,
                  color: isSelected
                      ? BsColors.textPrimary
                      : BsColors.textSecondary,
                ),
              ),
            ),
            Text(
              estimateLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BsTypography.caption.copyWith(
                color: BsColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
