import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';

/// 빛 맥동 공급: 0..1을 부드럽게 오가는 값을 builder에 전달
/// isActive가 꺼지거나 시스템 '동작 줄이기'가 켜지면 맥동을 멈추고 0으로 복귀
class BsGlowPulse extends StatefulWidget {
  const BsGlowPulse({
    super.key,
    required this.period,
    required this.builder,
    this.isActive = true,
  });

  // 0 > 1 > 0 한 바퀴 시간
  final Duration period;
  final bool isActive;
  final Widget Function(BuildContext context, Animation<double> pulse) builder;

  @override
  State<BsGlowPulse> createState() => _BsGlowPulseState();
}

class _BsGlowPulseState extends State<BsGlowPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period ~/ 2,
  );
  late final Animation<double> _pulse = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncController();
  }

  @override
  void didUpdateWidget(BsGlowPulse oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncController();
  }

  /// 맥동 조건(활성 + 동작 줄이기 꺼짐) 변화에 맞춰 시작·정지
  void _syncController() {
    final bool shouldPulse = widget.isActive && !BsMotion.isReduced(context);
    if (shouldPulse) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _pulse);
}
