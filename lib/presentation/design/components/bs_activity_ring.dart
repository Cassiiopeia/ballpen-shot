import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_progress_spinner.dart';

/// 작업 중 고리: 진행률만큼 찬 고리가 천천히 돎 (멈추지 않고 돌고 있음을 표시)
/// progress null이면 무한 회전 원, 동작 줄이기면 회전 없음
class BsActivityRing extends StatefulWidget {
  const BsActivityRing({super.key, this.progress, this.isActive = true});

  // 0..1, null이면 진행률 모름
  final double? progress;
  final bool isActive;

  // 시작 직후에도 도는 모습이 보이는 최소 호 길이 (진행률 문구에는 쓰지 않음)
  static const double minimumVisibleArc = 0.06;

  @override
  State<BsActivityRing> createState() => _BsActivityRingState();
}

class _BsActivityRingState extends State<BsActivityRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotation = AnimationController(
    vsync: this,
    duration: BsMotion.activityRotation,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncRotation();
  }

  @override
  void didUpdateWidget(BsActivityRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRotation();
  }

  /// 회전 조건(활성 + 진행률 있음 + 동작 줄이기 꺼짐)에 맞춰 시작·정지
  void _syncRotation() {
    final bool shouldRotate =
        widget.isActive &&
        widget.progress != null &&
        !BsMotion.isReduced(context);
    if (shouldRotate) {
      if (!_rotation.isAnimating) _rotation.repeat();
    } else {
      _rotation.stop();
    }
  }

  @override
  void dispose() {
    _rotation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double? progress = widget.progress;
    if (progress == null) {
      return const BsProgressSpinner(dimension: BsSizes.iconSmall);
    }
    return RotationTransition(
      turns: _rotation,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(
          end: progress.clamp(BsActivityRing.minimumVisibleArc, 1.0),
        ),
        duration: BsMotion.resolve(context, BsMotion.slow),
        curve: BsMotion.curve,
        builder: (BuildContext context, double arc, _) =>
            BsProgressSpinner(progress: arc, dimension: BsSizes.iconSmall),
      ),
    );
  }
}
