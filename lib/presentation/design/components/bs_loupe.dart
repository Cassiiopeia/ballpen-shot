import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_focus_brackets.dart';

/// 원형 확대경: 받은 장면(영상만)을 초점 중심으로 확대, 가운데 초점 괄호 (#316, #362)
/// 놓인 자리(장면과 같은 크기) 위쪽 모서리 중 손가락 반대편에 표시. 초점 null이면 사라지고 트리에서 빠짐
/// 화면을 비추는 방식이 아니라 장면을 한 번 더 그려, 선·손잡이는 확대경에 들어오지 않음. 터치는 받지 않음
class BsLoupe extends StatefulWidget {
  const BsLoupe({super.key, required this.focalPoint, required this.scene});

  // 화면에 보이는 크기 대비 확대 배율 (캔버스를 확대한 상태면 그 배율에 곱해짐)
  static const double magnificationScale = 2.5;
  // 지름 상한: 놓인 자리 짧은 변 대비
  static const double _maximumViewportRatio = 0.48;

  // 확대할 위치 (이 위젯 좌표), null이면 숨김
  final ValueListenable<Offset?> focalPoint;
  // 확대할 장면: 이 위젯과 같은 크기·같은 좌표
  final Widget scene;

  /// 놓인 자리 크기 > 지름
  static double resolveDiameter(Size viewportSize) {
    final double limit = viewportSize.shortestSide * _maximumViewportRatio;
    return limit < BsSizes.loupeDiameter ? limit : BsSizes.loupeDiameter;
  }

  /// 확대경 중심: 지금 자리가 손가락에서 떨어져 있으면 유지 (끄는 중 튀지 않게)
  /// 아니면 위 반대편 > 위 같은 편 > 아래 반대편 > 아래 같은 편
  static Offset resolveCenter({
    required Size viewportSize,
    required Offset focalPoint,
    Offset? previousCenter,
  }) {
    final double radius = resolveDiameter(viewportSize) / 2;
    final double inset = BsSpacing.sm + radius;
    final bool isFocalOnLeft = focalPoint.dx < viewportSize.width / 2;
    final double oppositeX = isFocalOnLeft ? viewportSize.width - inset : inset;
    final double sameX = isFocalOnLeft ? inset : viewportSize.width - inset;
    final double bottomY = viewportSize.height - inset;
    final List<Offset> corners = <Offset>[
      Offset(oppositeX, inset),
      Offset(sameX, inset),
      Offset(oppositeX, bottomY),
      Offset(sameX, bottomY),
    ];
    bool isClearOfFinger(Offset center) =>
        (focalPoint - center).distance >= radius + BsSizes.loupeFingerClearance;
    if (previousCenter != null &&
        corners.contains(previousCenter) &&
        isClearOfFinger(previousCenter)) {
      return previousCenter;
    }
    return corners.firstWhere(isClearOfFinger, orElse: () => corners.first);
  }

  @override
  State<BsLoupe> createState() => _BsLoupeState();
}

class _BsLoupeState extends State<BsLoupe> {
  // 끄는 동안의 자리 (끌기가 끝나면 비움)
  Offset? _center;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return ValueListenableBuilder<Offset?>(
            valueListenable: widget.focalPoint,
            builder: (BuildContext context, Offset? focalPoint, _) =>
                AnimatedSwitcher(
                  duration: BsMotion.resolve(context, BsMotion.fast),
                  switchInCurve: BsMotion.curve,
                  switchOutCurve: BsMotion.curve,
                  layoutBuilder:
                      (Widget? currentChild, List<Widget> previousChildren) =>
                          Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              ...previousChildren,
                              ?currentChild,
                            ],
                          ),
                  child: _buildPlacedLoupe(constraints.biggest, focalPoint),
                ),
          );
        },
      ),
    );
  }

  Widget _buildPlacedLoupe(Size viewportSize, Offset? focalPoint) {
    if (focalPoint == null) {
      _center = null;
      return const SizedBox.shrink();
    }
    // 영역 밖으로 끌어도 영역 가장자리를 비춤
    final Offset clampedFocalPoint = Offset(
      focalPoint.dx.clamp(0, viewportSize.width),
      focalPoint.dy.clamp(0, viewportSize.height),
    );
    final Offset center = _center = BsLoupe.resolveCenter(
      viewportSize: viewportSize,
      focalPoint: clampedFocalPoint,
      previousCenter: _center,
    );
    final double diameter = BsLoupe.resolveDiameter(viewportSize);
    return Stack(
      children: <Widget>[
        Positioned(
          left: center.dx - diameter / 2,
          top: center.dy - diameter / 2,
          width: diameter,
          height: diameter,
          child: _buildLens(viewportSize, clampedFocalPoint, diameter),
        ),
      ],
    );
  }

  /// 장면을 초점이 원 가운데에 오게 확대 > 원으로 자름 > 테두리·조준 괄호
  Widget _buildLens(Size viewportSize, Offset focalPoint, double diameter) {
    const double scale = BsLoupe.magnificationScale;
    return CustomPaint(
      foregroundPainter: const _LoupeAimPainter(),
      child: ClipOval(
        child: ColoredBox(
          color: BsColors.background,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: viewportSize.width,
            maxWidth: viewportSize.width,
            minHeight: viewportSize.height,
            maxHeight: viewportSize.height,
            child: Transform(
              transform: Matrix4.identity()
                ..translateByDouble(
                  diameter / 2 - focalPoint.dx * scale,
                  diameter / 2 - focalPoint.dy * scale,
                  0,
                  1,
                )
                ..scaleByDouble(scale, scale, 1, 1),
              child: widget.scene,
            ),
          ),
        ),
      ),
    );
  }
}

/// 흰 테두리(안팎 어두운 외곽선) + 가운데 초점 괄호
class _LoupeAimPainter extends CustomPainter {
  const _LoupeAimPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = size.shortestSide / 2;
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = BsColors.handleOutline
      ..strokeWidth = BsSizes.loupeBorderWidth + BsSizes.handleOutlineWidth * 2;
    canvas.drawCircle(center, radius, paint);
    canvas.drawCircle(
      center,
      radius,
      paint
        ..color = BsColors.selectionRing
        ..strokeWidth = BsSizes.loupeBorderWidth,
    );
    paintBsFocusBrackets(
      canvas,
      center: center,
      halfExtent: BsSizes.loupeAimHalfExtent,
      armLength: BsSizes.loupeAimArmLength,
      strokeWidth: BsSizes.loupeAimWidth,
    );
  }

  @override
  bool shouldRepaint(_LoupeAimPainter oldDelegate) => false;
}
