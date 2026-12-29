import 'package:flutter/widgets.dart';

import '../../../core/format/korean_line_break.dart';
import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_linear_progress.dart';

/// 단계 막대: 단계 수만큼 칸 + 아래 짧은 이름
/// 지난 단계는 다 참, 지금 단계는 짧은 빛이 오가며 '진행 중'만 표시(가짜 채움 없음), 남은 단계는 빔
class BsStepProgress extends StatelessWidget {
  const BsStepProgress({
    super.key,
    required this.stepLabels,
    required this.currentStepIndex,
    this.isPaused = false,
  });

  final List<String> stepLabels;
  final int currentStepIndex;
  // 진행이 멈춘 동안 빛 조각 고정
  final bool isPaused;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final (int stepIndex, String stepLabel)
            in stepLabels.indexed) ...<Widget>[
          if (stepIndex > 0) const SizedBox(width: BsSpacing.xs),
          Expanded(child: _buildStep(stepIndex, stepLabel)),
        ],
      ],
    );
  }

  Widget _buildStep(int stepIndex, String stepLabel) {
    return Column(
      children: <Widget>[
        if (stepIndex == currentStepIndex)
          _ActiveStepBar(isPaused: isPaused)
        else
          BsLinearProgress(progress: stepIndex < currentStepIndex ? 1 : 0),
        const SizedBox(height: BsSpacing.xs),
        Text(
          // 좁은 칸·큰 글자에서는 낱말 단위로 줄바꿈 (#955)
          KoreanLineBreak.keepWordsWhole(stepLabel),
          semanticsLabel: stepLabel,
          style: BsTypography.caption.copyWith(
            color: stepIndex <= currentStepIndex
                ? BsColors.textPrimary
                : BsColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// 지금 단계 칸: 흐린 줄 위로 짧은 빛 조각이 왼쪽 > 오른쪽 반복 (동작 줄이기·멈춤이면 가운데 고정)
class _ActiveStepBar extends StatefulWidget {
  const _ActiveStepBar({required this.isPaused});

  final bool isPaused;

  // 빛 조각 길이 (칸 폭 비율)
  static const double glintWidthFactor = 0.35;

  @override
  State<_ActiveStepBar> createState() => _ActiveStepBarState();
}

class _ActiveStepBarState extends State<_ActiveStepBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BsMotion.breathingPeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(_ActiveStepBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  void _syncMotion() {
    if (widget.isPaused || BsMotion.isReduced(context)) {
      _controller
        ..stop()
        ..value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final BorderRadius barRadius = BorderRadius.circular(BsRadius.pill);
    return RepaintBoundary(
      child: SizedBox(
        height: BsSizes.progressBarThickness,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: BsColors.trackInactive,
            borderRadius: barRadius,
          ),
          child: AnimatedBuilder(
            animation: _controller,
            builder: (BuildContext context, Widget? glint) => Align(
              // -1 왼쪽 끝 > 1 오른쪽 끝
              alignment: Alignment(
                BsMotion.curve.transform(_controller.value) * 2 - 1,
                0,
              ),
              child: glint,
            ),
            child: FractionallySizedBox(
              widthFactor: _ActiveStepBar.glintWidthFactor,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: BsColors.trackActive,
                  borderRadius: barRadius,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
