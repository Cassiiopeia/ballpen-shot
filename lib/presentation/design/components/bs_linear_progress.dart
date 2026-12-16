import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';

/// 얇은 진행 막대: 흐린 바탕 줄 + 채움 (값이 바뀌면 부드럽게 따라감)
/// progress null: 바탕 줄만 (차례 대기), isDanger: 위험 색 채움 (실패)
/// isWaiting: 값을 모르는 동안 바탕 줄이 천천히 밝아졌다 어두워짐 (추정값을 그리지 않음, 동작 줄이기면 고정)
class BsLinearProgress extends StatelessWidget {
  const BsLinearProgress({
    super.key,
    required this.progress,
    this.isDanger = false,
    this.isWaiting = false,
  });

  // 0..1
  final double? progress;
  final bool isDanger;
  final bool isWaiting;

  @override
  Widget build(BuildContext context) {
    final BorderRadius barRadius = BorderRadius.circular(BsRadius.pill);
    if (isWaiting) return const _WaitingTrack();
    return SizedBox(
      height: BsSizes.progressBarThickness,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: BsColors.trackInactive,
          borderRadius: barRadius,
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: (progress ?? 0).clamp(0.0, 1.0)),
          duration: BsMotion.resolve(context, BsMotion.slow),
          curve: BsMotion.curve,
          builder: (BuildContext context, double animatedValue, _) =>
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: animatedValue,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isDanger ? BsColors.danger : BsColors.trackActive,
                    borderRadius: barRadius,
                  ),
                ),
              ),
        ),
      ),
    );
  }
}

/// 값을 모를 때의 바탕 줄: 밝기만 천천히 오르내림
class _WaitingTrack extends StatefulWidget {
  const _WaitingTrack();

  @override
  State<_WaitingTrack> createState() => _WaitingTrackState();
}

class _WaitingTrackState extends State<_WaitingTrack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BsMotion.breathingPeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: BsSizes.progressBarThickness,
      child: AnimatedBuilder(
        animation: CurvedAnimation(
          parent: _controller,
          curve: Curves.easeInOut,
        ),
        builder: (BuildContext context, Widget? track) =>
            Opacity(opacity: 0.45 + 0.55 * _controller.value, child: track),
        child: const DecoratedBox(
          decoration: BoxDecoration(
            color: BsColors.trackInactive,
            borderRadius: BorderRadius.all(Radius.circular(BsRadius.pill)),
          ),
        ),
      ),
    );
  }
}
