import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';

/// 남은 횟수 골프공: 남은 만큼 밝은 공, 쓴 만큼 어두운 공 자국
/// 공은 날리지 않고 빛만 꺼짐 (돌려받으면 조용히 다시 켜짐), 가득 차면 빛이 한 번 훑음
/// 하루 개수가 많으면 공 하나 + 남은 숫자
class BsBallCount extends StatefulWidget {
  const BsBallCount({
    super.key,
    required this.remaining,
    required this.total,
    this.ballSize = BsSizes.countBall,
  });

  static const String _ballAsset = 'assets/illustrations/ball_count.webp';
  // 공을 늘어놓는 최대 개수
  static const int maximumSlots = 5;

  final int remaining;
  final int total;
  final double ballSize;

  @override
  State<BsBallCount> createState() => _BsBallCountState();
}

class _BsBallCountState extends State<BsBallCount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: BsMotion.countRefill,
  );
  bool _hasSweptOnEntry = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasSweptOnEntry) return;
    _hasSweptOnEntry = true;
    _sweepIfFull();
  }

  @override
  void didUpdateWidget(BsBallCount oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 둘 이상 한 번에 채워짐 = 날짜가 바뀜 (하나는 돌려받은 것)
    if (widget.remaining - oldWidget.remaining > 1) _sweepIfFull();
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  void _sweepIfFull() {
    if (widget.remaining < widget.total || BsMotion.isReduced(context)) return;
    _sweep.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.total > BsBallCount.maximumSlots) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _buildSlot(0, isLit: widget.remaining > 0),
          const SizedBox(width: BsSizes.countBallGap),
          Text('${widget.remaining}', style: BsTypography.label),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: BsSizes.countBallGap,
      children: <Widget>[
        for (int index = 0; index < widget.total; index++)
          _buildSlot(index, isLit: index < widget.remaining),
      ],
    );
  }

  /// 자리 하나: 자국 > 공 (밝기·크기) > 훑는 빛
  Widget _buildSlot(int index, {required bool isLit}) {
    // 왼쪽부터 차례로 훑음
    final Animation<double> glow = CurvedAnimation(
      parent: _sweep,
      curve: Interval(
        (index * 0.18).clamp(0, 0.5),
        (index * 0.18 + 0.5).clamp(0, 1),
      ),
    );
    return SizedBox.square(
      dimension: widget.ballSize,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // 공과 같은 지름: 위쪽이 어두운 오목한 자리 + 옅은 테두리
          const DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  BsColors.countSocketShade,
                  BsColors.countSocket,
                ],
              ),
              border: Border.fromBorderSide(
                BorderSide(color: BsColors.countSocketEdge, width: 1.5),
              ),
            ),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: isLit ? 1 : 0),
            duration: BsMotion.resolve(context, BsMotion.countBallOff),
            curve: BsMotion.curve,
            builder: (BuildContext context, double lit, Widget? ball) =>
                Opacity(
                  opacity: lit,
                  child: Transform.scale(scale: 0.86 + 0.14 * lit, child: ball),
                ),
            child: Image.asset(
              BsBallCount._ballAsset,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
          ),
          AnimatedBuilder(
            animation: glow,
            builder: (BuildContext context, Widget? child) {
              // 켜졌다 사라지는 한 번의 빛
              final double strength = 1 - (glow.value * 2 - 1).abs();
              if (strength <= 0) return const SizedBox.shrink();
              return Opacity(opacity: strength, child: child);
            },
            child: const DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[BsColors.countGlow, BsColors.transparent],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
