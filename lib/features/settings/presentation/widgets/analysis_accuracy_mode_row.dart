import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 설정 분석 방식 줄: 제목 줄 + 아래 세그먼트 3개 (가장 빠르게 / 빠르게 / 가장 정확하게), 누르면 바로 저장
class AnalysisAccuracyModeRow extends ConsumerWidget {
  const AnalysisAccuracyModeRow({super.key});

  static const String _title = '분석 방식';
  static const List<BsSegmentOption<AnalysisAccuracyMode>> _modeOptions =
      <BsSegmentOption<AnalysisAccuracyMode>>[
        BsSegmentOption<AnalysisAccuracyMode>(
          label: '가장 빠르게',
          value: AnalysisAccuracyMode.quickest,
        ),
        BsSegmentOption<AnalysisAccuracyMode>(
          label: '빠르게',
          value: AnalysisAccuracyMode.fast,
        ),
        BsSegmentOption<AnalysisAccuracyMode>(
          label: '가장 정확하게',
          value: AnalysisAccuracyMode.best,
        ),
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SettingsRow(icon: Icons.speed_rounded, title: _title),
        // 세그먼트 좌우·아래 여백은 SettingsRow 안쪽 여백과 맞춤
        Padding(
          padding: const EdgeInsets.only(
            left: BsSpacing.lg,
            right: BsSpacing.lg,
            bottom: BsSpacing.md,
          ),
          child: BsSegmentedControl<AnalysisAccuracyMode>(
            options: _modeOptions,
            selectedValue: ref.watch(analysisAccuracyModeProvider),
            onChanged: ref
                .read(analysisAccuracyModeProvider.notifier)
                .selectMode,
          ),
        ),
      ],
    );
  }
}
