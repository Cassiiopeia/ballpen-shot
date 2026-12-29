import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import 'bs_illustration.dart';

/// 검은 바탕의 실사 골프공 하나, 빛만 천천히 훑음 (빈 홈, 분석 알림 시트 공용): 비율 3:4, 자리에 맞춤
/// 그림과 빛 모두 공 원 안에만 그려 검정이 아닌 바탕(시트)에도 네모 자국이 없음, 동작 줄이기면 빛 없이 공만
class BsBallLightScene extends StatefulWidget {
  const BsBallLightScene({super.key});

  @override
  State<BsBallLightScene> createState() => _BsBallLightSceneState();
}

class _BsBallLightSceneState extends State<BsBallLightScene>
    with SingleTickerProviderStateMixin {
  // 렌더 750x1000, 공이 폭의 88%
  static const double _aspectRatio = 3 / 4;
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
    return AspectRatio(
      aspectRatio: _aspectRatio,
      child: CustomPaint(
        foregroundPainter: _BallLightPainter(_sweep),
        // 공을 살짝 어둡게 깔아 지나가는 빛이 보이게 (검정 바탕은 그대로)
        child: const ClipOval(
          clipper: _BallClipper(),
          child: Opacity(
            opacity: _ballBrightness,
            child: BsIllustration.fill(kind: BsIllustrationKind.updateBallLast),
          ),
        ),
      ),
    );
  }
}

// 렌더 안 공의 가운데(폭·높이 비율)
const Offset _ballCenterRatio = Offset(0.5, 0.525);

/// 그림에서 공만 남김 (가장자리 빛까지 포함하는 반지름, 폭 비율)
class _BallClipper extends CustomClipper<Rect> {
  const _BallClipper();

  static const double _radius = 0.446;

  @override
  Rect getClip(Size size) => Rect.fromCircle(
    center: Offset(
      size.width * _ballCenterRatio.dx,
      size.height * _ballCenterRatio.dy,
    ),
    radius: size.width * _radius,
  );

  @override
  bool shouldReclip(_BallClipper oldClipper) => false;
}

/// 공 위를 비스듬히 지나가는 빛 한 줄기 (지나간 뒤 잠시 쉼)
class _BallLightPainter extends CustomPainter {
  _BallLightPainter(this.sweep) : super(repaint: sweep);

  final Animation<double> sweep;

  // 빛을 그리는 반지름 (폭 비율), 가장자리 안쪽까지만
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
      size.width * _ballCenterRatio.dx,
      size.height * _ballCenterRatio.dy,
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
