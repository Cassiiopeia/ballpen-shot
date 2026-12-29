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

/// 값을 모를 때의 바탕 줄: 채움 없이 옅은 빛이 줄을 따라 천천히 지나감 (동작 줄이기면 막대를 그리지 않음)
class _WaitingTrack extends StatefulWidget {
  const _WaitingTrack();

  @override
  State<_WaitingTrack> createState() => _WaitingTrackState();
}

class _WaitingTrackState extends State<_WaitingTrack>
    with SingleTickerProviderStateMixin {
  // 빛이 줄 한 번 지나가는 시간
  static const Duration _sweepPeriod = Duration(milliseconds: 1800);
  // 빛 폭 (줄 폭 대비)
  static const double _lightWidthFraction = 0.35;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _sweepPeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _controller.stop();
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
    if (BsMotion.isReduced(context)) {
      return const SizedBox(height: BsSizes.progressBarThickness);
    }
    return RepaintBoundary(
      child: SizedBox(
        height: BsSizes.progressBarThickness,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(BsRadius.pill),
          child: DecoratedBox(
            decoration: const BoxDecoration(color: BsColors.trackInactive),
            child: AnimatedBuilder(
              animation: _controller,
              builder: (BuildContext context, Widget? _) {
                // 빛 중심이 줄 밖 왼쪽에서 밖 오른쪽까지 지나감 (끝에서 부드럽게 들어오고 나감)
                final double position =
                    -_lightWidthFraction +
                    Curves.easeInOut.transform(_controller.value) *
                        (1 + 2 * _lightWidthFraction);
                return FractionallySizedBox(
                  alignment: Alignment(position * 2 - 1, 0),
                  widthFactor: _lightWidthFraction,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          BsColors.transparent,
                          BsColors.trackActive,
                          BsColors.transparent,
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
