import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';

/// 등장 효과: 아래에서 6px 올라오며 0.32초 동안 나타남, delay로 순서 지정
/// 시스템 '동작 줄이기'면 바로 나타남. 상황이 바뀌면 key를 바꿔 다시 재생
class BsRiseIn extends StatefulWidget {
  const BsRiseIn({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  State<BsRiseIn> createState() => _BsRiseInState();
}

class _BsRiseInState extends State<BsRiseIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BsMotion.slow + widget.delay,
  );
  // 지연 구간 동안은 0, 이후 곡선을 따라 1까지
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      widget.delay.inMicroseconds /
          (BsMotion.slow + widget.delay).inMicroseconds,
      1,
      curve: BsMotion.curve,
    ),
  );
  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    if (BsMotion.isReduced(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        return Opacity(
          opacity: _progress.value,
          child: Transform.translate(
            offset: Offset(0, (1 - _progress.value) * BsSizes.riseInDistance),
            child: child,
          ),
        );
      },
    );
  }
}
