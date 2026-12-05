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
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 방식 고르기 (편집 화면 분석 탭·설정 화면 공통): 선택지 4줄(프리셋 3 + 직접 설정) + 오른쪽 예상 시간 + 선택 표시
/// 직접 설정을 고르면 바로 아래에 3항목 펼침, 누르면 바로 저장
class AnalysisMethodPicker extends ConsumerWidget {
  const AnalysisMethodPicker({
    super.key,
    required this.referenceVideoSeconds,
    this.horizontalPadding = 0,
  });

  // 예상 시간 기준 영상 길이 (편집 화면은 지금 영상, 설정은 기준 길이)
  final double referenceVideoSeconds;
  // 줄 좌우 여백 (설정 줄 안쪽 여백과 맞출 때)
  final double horizontalPadding;

  static const Widget _rowDivider = Divider(
    height: BsSizes.borderWidth,
    thickness: BsSizes.borderWidth,
    color: BsColors.separatorLine,
  );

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
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final AnalysisAccuracyMode mode
              in AnalysisAccuracyMode.values) ...<Widget>[
            _AnalysisMethodOptionRow(
              label: AnalysisMethodLabels.toModeLabel(mode),
              estimateLabel: estimateOf(
                AnalysisMethodSettings.fromPreset(mode),
              ),
              isSelected: selection.presetMode == mode,
              onPressed: () => notifier.selectMode(mode),
            ),
            _rowDivider,
          ],
          _AnalysisMethodOptionRow(
            label: AnalysisMethodLabels.customTitle,
            estimateLabel: estimateOf(selection.customSettings),
            isSelected: selection.isCustom,
            onPressed: notifier.selectCustom,
          ),
          if (selection.isCustom)
            AnalysisCustomSettingsSection(
              settings: selection.customSettings,
              onChanged: notifier.updateCustomSettings,
            ),
        ],
      ),
    );
  }
}

/// 선택지 한 줄: 이름 | 예상 시간 · 선택 표시
class _AnalysisMethodOptionRow extends StatelessWidget {
  const _AnalysisMethodOptionRow({
    required this.label,
    required this.estimateLabel,
    required this.isSelected,
    required this.onPressed,
  });

  final String label;
  final String estimateLabel;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: label,
      semanticValue: estimateLabel,
      isSelected: isSelected,
      onPressed: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: BsSpacing.md),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: BsTypography.body.copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : null,
                ),
              ),
            ),
            Text(
              estimateLabel,
              style: BsTypography.caption.copyWith(
                color: BsColors.textSecondary,
              ),
            ),
            const SizedBox(width: BsSpacing.md),
            BsSelectionMark(isSelected: isSelected),
          ],
        ),
      ),
    );
  }
}
