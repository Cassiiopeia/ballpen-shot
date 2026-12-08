import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';

/// 뼈대 칸 한 개: 불러오는 중 내용이 놓일 자리의 면
class BsSkeletonBlock extends StatelessWidget {
  const BsSkeletonBlock({
    super.key,
    this.width,
    this.height,
    this.radius = BsRadius.sm,
  });

  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: BsColors.card,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// 뼈대 묶음 맥동: 옅어졌다 돌아오기 반복 (동작 줄이기면 고정)
class BsSkeletonPulse extends StatefulWidget {
  const BsSkeletonPulse({super.key, required this.child});

  final Widget child;

  @override
  State<BsSkeletonPulse> createState() => _BsSkeletonPulseState();
}

class _BsSkeletonPulseState extends State<BsSkeletonPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BsMotion.skeletonPulse,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _controller
        ..stop()
        ..value = 0;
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
    return FadeTransition(
      opacity: Tween<double>(
        begin: 1,
        end: BsMotion.skeletonMinimumOpacity,
      ).animate(_controller),
      child: widget.child,
    );
  }
}
