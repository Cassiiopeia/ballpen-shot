import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 빈 홈 장면: 검은 무대의 골프공 하나, 빛만 천천히 훑음 (날아가지 않음)
/// 빛은 공 원 안에만 그려 그림 둘레에 네모 자국이 없음, 동작 줄이기면 빛 없이 공만
class HomeBallScene extends StatefulWidget {
  const HomeBallScene({super.key});

  @override
  State<HomeBallScene> createState() => _HomeBallSceneState();
}

class _HomeBallSceneState extends State<HomeBallScene>
    with SingleTickerProviderStateMixin {
  // 렌더 750x1000, 공이 폭의 88%: 화면에서 공이 너무 크지 않게 줄임
  static const double _aspectRatio = 3 / 4;
  static const double _widthFraction = 0.66;
  static const double _ballBrightness = 0.86;

  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: BsMotion.lightSweepPeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _sweep.stop();
      _sweep.value = 0;
    } else if (!_sweep.isAnimating) {
      _sweep.repeat();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BsRiseIn(
      child: Center(
        child: FractionallySizedBox(
          widthFactor: _widthFraction,
          child: AspectRatio(
            aspectRatio: _aspectRatio,
            child: CustomPaint(
              foregroundPainter: _BallLightPainter(_sweep),
              // 공을 살짝 어둡게 깔아 지나가는 빛이 보이게 (검정 바탕은 그대로)
              child: const Opacity(
                opacity: _ballBrightness,
                child: BsIllustration.fill(
                  kind: BsIllustrationKind.updateBallLast,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 공 위를 비스듬히 지나가는 빛 한 줄기 (지나간 뒤 잠시 쉼)
class _BallLightPainter extends CustomPainter {
  _BallLightPainter(this.sweep) : super(repaint: sweep);

  final Animation<double> sweep;

  // 렌더 안 공의 가운데(폭·높이 비율)와 반지름(폭 비율), 가장자리 안쪽까지만
  static const Offset _ballCenter = Offset(0.5, 0.525);
  static const double _ballRadius = 0.432;
  // 빛 띠의 반폭, 가장 밝은 곳의 세기, 띠 가운데가 지나는 구간 (공 대각선 대비)
  static const double _halfWidth = 0.36;
  static const double _strength = 0.7;
  static const double _from = -0.36;
  static const double _to = 1.36;
  // 한 주기 중 빛이 지나가는 비율 (나머지는 쉼)
  static const double _travelFraction = 0.75;

  @override
  void paint(Canvas canvas, Size size) {
    if (sweep.value <= 0 || sweep.value >= _travelFraction) return;
    final double progress = Curves.easeInOut.transform(
      sweep.value / _travelFraction,
    );
    final Offset center = Offset(
      size.width * _ballCenter.dx,
      size.height * _ballCenter.dy,
    );
    final Rect ball = Rect.fromCircle(
      center: center,
      radius: size.width * _ballRadius,
    );
    final Offset diagonal = ball.bottomRight - ball.topLeft;
    final Offset band =
        ball.topLeft + diagonal * (_from + (_to - _from) * progress);
    canvas.drawOval(
      ball,
      Paint()
        ..blendMode = BlendMode.overlay
        ..shader = ui.Gradient.linear(
          band - diagonal * _halfWidth,
          band + diagonal * _halfWidth,
          <Color>[
            BsColors.transparent,
            BsColors.lightSweep.withValues(alpha: _strength),
            BsColors.transparent,
          ],
          const <double>[0, 0.5, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_BallLightPainter oldDelegate) =>
      oldDelegate.sweep != sweep;
}
