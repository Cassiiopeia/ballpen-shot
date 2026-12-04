import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_linear_progress.dart';

/// 단계 막대: 단계 수만큼 칸 + 아래 짧은 이름
/// 지난 단계는 다 참, 지금 단계는 시간에 따라 천천히 차오름(다음 단계 신호에 다시 시작), 남은 단계는 빔
class BsStepProgress extends StatelessWidget {
  const BsStepProgress({
    super.key,
    required this.stepLabels,
    required this.currentStepIndex,
  });

  final List<String> stepLabels;
  final int currentStepIndex;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final (int stepIndex, String stepLabel)
            in stepLabels.indexed) ...<Widget>[
          if (stepIndex > 0) const SizedBox(width: BsSpacing.xs),
          Expanded(child: _buildStep(context, stepIndex, stepLabel)),
        ],
      ],
    );
  }

  Widget _buildStep(BuildContext context, int stepIndex, String stepLabel) {
    final bool isCurrent = stepIndex == currentStepIndex;
    return Column(
      children: <Widget>[
        if (isCurrent)
          _buildCreepingBar(context)
        else
          BsLinearProgress(progress: stepIndex < currentStepIndex ? 1 : 0),
        const SizedBox(height: BsSpacing.xs),
        Text(
          stepLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BsTypography.caption.copyWith(
            color: stepIndex <= currentStepIndex
                ? BsColors.textPrimary
                : BsColors.textSecondary,
          ),
        ),
      ],
    );
  }

  /// 지금 단계 칸: 단계가 바뀌면 0부터 상한까지 감속하며 차오름 (동작 줄이기면 상한의 절반에 멈춤)
  Widget _buildCreepingBar(BuildContext context) {
    if (BsMotion.isReduced(context)) {
      return const BsLinearProgress(progress: BsMotion.stepCreepLimit / 2);
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey<int>(currentStepIndex),
      tween: Tween<double>(begin: 0, end: BsMotion.stepCreepLimit),
      duration: BsMotion.stepCreep,
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double creep, _) =>
          BsLinearProgress(progress: creep),
    );
  }
}
