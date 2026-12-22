import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_accuracy_mode.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 소개의 두 질문 한 판: 거리 단위, 분석 방식 (고르면 바로 보통 설정에 저장, 둘째 사본 없음)
/// 분석 방식은 두 가지만: 빠르게(fast), 가장 정확하게(best)
class IntroSettingsSheet extends ConsumerWidget {
  const IntroSettingsSheet({super.key});

  static const String distanceQuestion = '거리';
  static const String analysisQuestion = '분석';
  // 한 샷 분석 시간: 아이폰 12 mini 실측 (#556), 기기마다 달라서 뒤 줄에 알림
  static const String timePerShotHint = '한 샷에 빠르게 약 3분 · 가장 정확하게 약 7~12분';
  static const String changeLaterHint = '휴대폰마다 달라요 · 설정에서 바꿀 수 있어요';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DistanceUnit unit = ref.watch(distanceUnitProvider);
    final AnalysisAccuracyMode mode = ref.watch(analysisAccuracyModeProvider);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsPanel(
          padding: const EdgeInsets.all(BsSpacing.cardInset),
          child: Column(
            children: <Widget>[
              _QuestionRow(
                question: distanceQuestion,
                control: BsSegmentedControl<DistanceUnit>(
                  options: <BsSegmentOption<DistanceUnit>>[
                    for (final DistanceUnit option in DistanceUnit.values)
                      BsSegmentOption<DistanceUnit>(
                        label: ShotMarkerTexts.toUnitLabel(option),
                        value: option,
                      ),
                  ],
                  selectedValue: unit,
                  onChanged: ref.read(distanceUnitProvider.notifier).selectUnit,
                ),
              ),
              const SizedBox(height: BsSpacing.md),
              _QuestionRow(
                question: analysisQuestion,
                control: BsSegmentedControl<AnalysisAccuracyMode>(
                  options: <BsSegmentOption<AnalysisAccuracyMode>>[
                    for (final AnalysisAccuracyMode option
                        in <AnalysisAccuracyMode>[
                          AnalysisAccuracyMode.fast,
                          AnalysisAccuracyMode.best,
                        ])
                      BsSegmentOption<AnalysisAccuracyMode>(
                        label: AnalysisMethodLabels.toModeLabel(option),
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
          KoreanLineBreak.keepWordsWhole(timePerShotHint),
          semanticsLabel: timePerShotHint,
          textAlign: TextAlign.center,
          style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xs),
        Text(
          KoreanLineBreak.keepWordsWhole(changeLaterHint),
          semanticsLabel: changeLaterHint,
          textAlign: TextAlign.center,
          style: BsTypography.caption.copyWith(color: BsColors.textMeta),
        ),
      ],
    );
  }
}

/// 질문 한 줄: 왼쪽 질문 이름 + 오른쪽 큰 선택지
class _QuestionRow extends StatelessWidget {
  const _QuestionRow({required this.question, required this.control});

  final String question;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(
          // 질문 이름 칸은 글자 크기를 따라 넓어짐 (두 글자가 세로로 갈리지 않게)
          width: MediaQuery.textScalerOf(
            context,
          ).scale(BsSizes.introQuestionLabelWidth),
          child: Text(
            question,
            style: BsTypography.label.copyWith(color: BsColors.textSecondary),
          ),
        ),
        Expanded(child: control),
      ],
    );
  }
}
