import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 방식 고르기 (편집 화면 분석 탭): 머리 줄(이름 + 고른 방식 예상 시간) > 한 줄 세그먼트(프리셋 3 + 직접 설정 아이콘)
/// 직접 설정을 누르면 onCustomSettingsPressed 로 3항목 시트, 누르면 바로 저장
class AnalysisMethodPicker extends ConsumerWidget {
  const AnalysisMethodPicker({
    super.key,
    required this.referenceVideoSeconds,
    required this.onCustomSettingsPressed,
  });

  // 예상 시간 기준 영상 길이 (지금 영상)
  final double referenceVideoSeconds;
  final VoidCallback onCustomSettingsPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AnalysisMethodSelection selection = ref.watch(
      analysisMethodSelectionProvider,
    );
    final AnalysisMethodSettings settings = selection.effectiveSettings;
    final String estimateLabel = AnalysisMethodLabels.formatEstimate(
      AnalysisDurationEstimator.estimate(
        methodSettings: settings,
        videoDurationSeconds: referenceVideoSeconds,
        recordedSecondsPerVideoSecond:
            ref.watch(analysisSpeedRecordProvider)[settings.resultKey] ??
            const <double>[],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _buildHeader(estimateLabel),
        const SizedBox(height: BsSpacing.xs),
        _buildSegments(ref, selection),
      ],
    );
  }

  Widget _buildHeader(String estimateLabel) {
    return Row(
      children: <Widget>[
        const Expanded(
          child: Text(
            AnalysisMethodLabels.title,
            style: BsTypography.sectionTitle,
          ),
        ),
        Text(
          estimateLabel,
          style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
        ),
      ],
    );
  }

  /// null = 직접 설정 칸
  Widget _buildSegments(WidgetRef ref, AnalysisMethodSelection selection) {
    return BsSegmentedControl<AnalysisAccuracyMode?>(
      isCompact: true,
      options: <BsSegmentOption<AnalysisAccuracyMode?>>[
        for (final AnalysisAccuracyMode mode in AnalysisAccuracyMode.values)
          BsSegmentOption<AnalysisAccuracyMode?>(
            label: AnalysisMethodLabels.toModeLabel(mode),
            value: mode,
          ),
        const BsSegmentOption<AnalysisAccuracyMode?>(
          label: AnalysisMethodLabels.customTitle,
          value: null,
          icon: Icons.tune_rounded,
        ),
      ],
      selectedValue: selection.presetMode,
      onChanged: (AnalysisAccuracyMode? mode) {
        final AnalysisMethodSelectionNotifier notifier = ref.read(
          analysisMethodSelectionProvider.notifier,
        );
        if (mode != null) {
          notifier.selectMode(mode);
          return;
        }
        notifier.selectCustom();
        onCustomSettingsPressed();
      },
    );
  }
}
