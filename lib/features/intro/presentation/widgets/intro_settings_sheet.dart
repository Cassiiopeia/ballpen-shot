import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 소개의 두 질문 한 판: 거리 단위, 분석 방식 (고르면 바로 보통 설정에 저장, 둘째 사본 없음)
/// 분석 방식은 두 가지만: 빠르게(fast), 가장 정확하게(best)
class IntroSettingsSheet extends ConsumerWidget {
  const IntroSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final DistanceUnit unit = ref.watch(distanceUnitProvider);
    final AnalysisAccuracyMode mode = ref.watch(analysisAccuracyModeProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsPanel(
          padding: const EdgeInsets.all(BsSpacing.cardInset),
          child: _Questions(
            rows: <(String, Widget)>[
              (
                texts.introDistanceQuestion,
                BsSegmentedControl<DistanceUnit>(
                  options: <BsSegmentOption<DistanceUnit>>[
                    for (final DistanceUnit option in DistanceUnit.values)
                      BsSegmentOption<DistanceUnit>(
                        label: switch (option) {
                          DistanceUnit.meter => texts.unitMeter,
                          DistanceUnit.yard => texts.unitYard,
                        },
                        value: option,
                      ),
                  ],
                  selectedValue: unit,
                  onChanged: ref.read(distanceUnitProvider.notifier).selectUnit,
                ),
              ),
              (
                texts.introAnalysisQuestion,
                BsSegmentedControl<AnalysisAccuracyMode>(
                  options: <BsSegmentOption<AnalysisAccuracyMode>>[
                    for (final AnalysisAccuracyMode option
                        in <AnalysisAccuracyMode>[
                          AnalysisAccuracyMode.fast,
                          AnalysisAccuracyMode.best,
                        ])
                      BsSegmentOption<AnalysisAccuracyMode>(
                        label: option == AnalysisAccuracyMode.best
                            ? texts.analysisBest
                            : texts.analysisFast,
                        value: option,
                      ),
                  ],
                  // 두 선택지 밖의 저장값은 '빠르게' 쪽으로 보임 (바꾸기 전에는 저장값 그대로)
                  selectedValue: mode == AnalysisAccuracyMode.best
                      ? AnalysisAccuracyMode.best
                      : AnalysisAccuracyMode.fast,
                  onChanged: ref
                      .read(analysisMethodSelectionProvider.notifier)
                      .selectMode,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: BsSpacing.md),
        Text(
          KoreanLineBreak.keepWordsWhole(texts.introTimePerShotHint),
          semanticsLabel: texts.introTimePerShotHint,
          textAlign: TextAlign.center,
          style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xs),
        Text(
          KoreanLineBreak.keepWordsWhole(texts.introChangeLaterHint),
          semanticsLabel: texts.introChangeLaterHint,
          textAlign: TextAlign.center,
          style: BsTypography.caption.copyWith(color: BsColors.textMeta),
        ),
      ],
    );
  }
}

/// 질문 두 줄: 왼쪽 질문 이름(가장 긴 이름 폭) + 오른쪽 선택지, 큰 글자면 이름 아래 선택지
class _Questions extends StatelessWidget {
  const _Questions({required this.rows});

  final List<(String, Widget)> rows;

  // 이 배율을 넘으면 한 줄에 함께 두지 않음
  static const double _stackedTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final TextStyle style = BsTypography.label.copyWith(
      color: BsColors.textSecondary,
    );
    if (MediaQuery.textScalerOf(context).scale(1) > _stackedTextScale) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (String question, Widget control) in rows) ...<Widget>[
            Text(question, style: style),
            const SizedBox(height: BsSpacing.sm),
            control,
            const SizedBox(height: BsSpacing.md),
          ],
        ],
      );
    }
    return Table(
      columnWidths: const <int, TableColumnWidth>{
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: <TableRow>[
        for (final (String question, Widget control) in rows)
          TableRow(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(right: BsSpacing.md),
                child: Text(question, style: style),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: BsSpacing.xs + BsSpacing.xxs,
                ),
                child: control,
              ),
            ],
          ),
      ],
    );
  }
}
