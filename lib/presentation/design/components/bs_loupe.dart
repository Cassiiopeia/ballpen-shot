import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';

/// 원형 확대경: 지금 화면(영상·선·손잡이)을 초점 중심으로 확대, 가운데 십자 (#316)
/// 놓인 자리 크기만큼 차지하고 초점은 그 좌표로 받음. 그림은 앱 오버레이(위 줄·알약 위)에 그려 가리지 않음
/// 초점 위 > 위 끝(안전 영역)이면 옆으로, 초점 null이면 사라짐. 터치는 받지 않음
class BsLoupe extends StatefulWidget {
  const BsLoupe({
    super.key,
    required this.focalPoint,
    this.magnificationScale = defaultMagnificationScale,
  });

  // 확대경 배율: 화면 그대로 x 2 (캔버스를 확대한 상태면 그 배율에 곱해짐)
  static const double defaultMagnificationScale = 2;

  // 확대할 위치 (이 위젯 좌표), null이면 숨김
  final ValueListenable<Offset?> focalPoint;
  final double magnificationScale;

  /// 확대경 중심 자리: 초점 위 > 위가 모자라면 초점 옆(넓은 쪽) > 영역 안으로 제한
  static Offset resolveCenter({
    required Offset focalPoint,
    required Rect bounds,
  }) {
    const double radius = BsSizes.loupeDiameter / 2;
    const double distance = BsSizes.loupeFocalDistance;
    final Offset aboveCenter = focalPoint.translate(0, -distance);
    final Offset center = aboveCenter.dy - radius >= bounds.top
        ? aboveCenter
        : Offset(
            focalPoint.dx > bounds.center.dx
                ? focalPoint.dx - distance
                : focalPoint.dx + distance,
            math.max(focalPoint.dy, bounds.top + radius),
          );
    return Offset(
      _clampInside(center.dx, bounds.left, bounds.right, radius),
      _clampInside(center.dy, bounds.top, bounds.bottom, radius),
    );
  }

  // 영역이 지름보다 좁으면 가운데
  static double _clampInside(
    double coordinate,
    double start,
    double end,
    double radius,
  ) {
    if (end - start < radius * 2) return (start + end) / 2;
    return coordinate.clamp(start + radius, end - radius);
  }

  @override
  State<BsLoupe> createState() => _BsLoupeState();
}

class _BsLoupeState extends State<BsLoupe> {
  // 오버레이는 늘 붙여 두고 보임은 투명도로 (투명도 0이면 그리지 않아 끄는 동안만 확대 비용)
  final OverlayPortalController _overlayController = OverlayPortalController()
    ..show();
  // 사라지는 동안 마지막 자리 유지 (오버레이 좌표)
  Offset _lastFocalPoint = Offset.zero;
  Offset _lastCenter = Offset.zero;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Offset?>(
      valueListenable: widget.focalPoint,
      builder: (BuildContext context, Offset? focalPoint, Widget? child) {
        // 오버레이 쪽은 배치 단계에서 이 위젯 크기·위치를 받아 그림 (첫 프레임도 정확)
        return OverlayPortal.overlayChildLayoutBuilder(
          controller: _overlayController,
          overlayChildBuilder:
              (BuildContext overlayContext, OverlayChildLayoutInfo layoutInfo) {
                if (focalPoint != null) {
                  _updatePlacement(overlayContext, layoutInfo, focalPoint);
                }
                return _buildPositionedLoupe(isVisible: focalPoint != null);
              },
          child: child,
        );
      },
      child: const SizedBox.expand(),
    );
  }

  /// 이 위젯 좌표 초점 > 이 위젯 영역 안으로 제한 > 오버레이 좌표, 확대경 중심 계산
  void _updatePlacement(
    BuildContext overlayContext,
    OverlayChildLayoutInfo layoutInfo,
    Offset focalPoint,
  ) {
    // 영역 밖으로 끌어도 영역 가장자리를 비춤
    final Offset clampedFocalPoint = Offset(
      focalPoint.dx.clamp(0, layoutInfo.childSize.width),
      focalPoint.dy.clamp(0, layoutInfo.childSize.height),
    );
    _lastFocalPoint = MatrixUtils.transformPoint(
      layoutInfo.childPaintTransform,
      clampedFocalPoint,
    );
    // 위 안전 영역(상태 표시줄·노치) 아래만
    _lastCenter = BsLoupe.resolveCenter(
      focalPoint: _lastFocalPoint,
      bounds: Rect.fromLTRB(
        0,
        MediaQuery.paddingOf(overlayContext).top,
        layoutInfo.overlaySize.width,
        layoutInfo.overlaySize.height,
      ),
    );
  }

  Widget _buildPositionedLoupe({required bool isVisible}) {
    final Duration fadeDuration = BsMotion.resolve(context, BsMotion.fast);
    return Positioned(
      left: _lastCenter.dx - BsSizes.loupeDiameter / 2,
      top: _lastCenter.dy - BsSizes.loupeDiameter / 2,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: isVisible ? 1 : 0,
          duration: fadeDuration,
          curve: BsMotion.curve,
          child: AnimatedScale(
            scale: isVisible ? 1 : BsMotion.enterScale,
            duration: fadeDuration,
            curve: BsMotion.curve,
            child: _buildMagnifier(),
          ),
        ),
      ),
    );
  }

  Widget _buildMagnifier() {
    return RawMagnifier(
      size: const Size.square(BsSizes.loupeDiameter),
      magnificationScale: widget.magnificationScale,
      // 확대경 중심 <-> 초점 차이만큼 떨어진 화면을 비춤
      focalPointOffset: _lastFocalPoint - _lastCenter,
      decoration: const MagnifierDecoration(
        shape: CircleBorder(
          side: BorderSide(
            color: BsColors.selectionRing,
            width: BsSizes.loupeBorderWidth,
          ),
        ),
      ),
      child: const CustomPaint(painter: _LoupeCrosshairPainter()),
    );
  }
}

/// 가운데 십자: 가운데를 비운 4갈래 (공이 가리지 않게), 밝은 영상 위 구분용 어두운 외곽선
/// 흰 테두리 안쪽 어두운 고리 (그림자는 확대 화면을 어둡게 해서 쓰지 않음)
class _LoupeCrosshairPainter extends CustomPainter {
  const _LoupeCrosshairPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final Paint outlinePaint = Paint()
      ..color = BsColors.handleOutline
      ..strokeWidth =
          BsSizes.loupeCrosshairWidth + BsSizes.handleOutlineWidth * 2
      ..strokeCap = StrokeCap.round;
    final Paint linePaint = Paint()
      ..color = BsColors.selectionRing
      ..strokeWidth = BsSizes.loupeCrosshairWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(
      center,
      size.shortestSide / 2 -
          BsSizes.loupeBorderWidth -
          BsSizes.handleOutlineWidth / 2,
      Paint()
        ..color = BsColors.handleOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = BsSizes.handleOutlineWidth,
    );
    for (final Paint paint in <Paint>[outlinePaint, linePaint]) {
      for (final Offset direction in const <Offset>[
        Offset(1, 0),
        Offset(-1, 0),
        Offset(0, 1),
        Offset(0, -1),
      ]) {
        canvas.drawLine(
          center + direction * BsSizes.loupeCrosshairGap,
          center +
              direction *
                  (BsSizes.loupeCrosshairGap + BsSizes.loupeCrosshairArm),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LoupeCrosshairPainter oldDelegate) => false;
}
