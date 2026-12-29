import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';

/// 빛 한 줄기: 그림 위를 비스듬히 지나가고 잠시 쉼 (검은 무대는 검게 남음)
/// 시스템 '동작 줄이기'면 빛 없이 그림만, 화면이 가려지면 TickerMode 로 멈춤
class BsLightSweep extends StatefulWidget {
  const BsLightSweep({super.key, required this.child});

  final Widget child;

  @override
  State<BsLightSweep> createState() => _BsLightSweepState();
}

class _BsLightSweepState extends State<BsLightSweep>
    with SingleTickerProviderStateMixin {
  // 빛 띠의 반폭 (그림 폭 대비), 띠가 화면 밖에서 시작해 밖으로 나가는 이동 거리
  static const double _halfWidth = 0.18;
  static const double _travel = 2;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: BsMotion.lightSweepPeriod,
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
    if (BsMotion.isReduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        // 지나가는 구간 0..1, 나머지는 화면 밖에서 쉼
        final double progress = BsMotion.curve.transform(
          (_controller.value / BsMotion.lightSweepTravelFraction).clamp(0, 1),
        );
        final double center = -0.5 + progress * _travel;
        return ShaderMask(
          blendMode: BlendMode.overlay,
          shaderCallback: (Rect bounds) => LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: const <Color>[
              BsColors.transparent,
              BsColors.lightSweep,
              BsColors.transparent,
            ],
            stops: <double>[
              (center - _halfWidth).clamp(0, 1),
              center.clamp(0, 1),
              (center + _halfWidth).clamp(0, 1),
            ],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}
