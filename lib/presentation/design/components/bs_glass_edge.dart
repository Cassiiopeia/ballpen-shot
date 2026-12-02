import 'package:flutter/widgets.dart';

import '../tokens/bs_glass.dart';
import '../tokens/bs_spacing.dart';

/// 유리 가장자리 장식: 상단 반사광 + 얇은 테두리 (BsGlassSurface와 카드 덧그림 공통 원본)
BoxDecoration buildBsGlassEdgeDecoration({
  required BsGlassStyle style,
  required BoxShape shape,
  BorderRadius? borderRadius,
}) {
  return BoxDecoration(
    shape: shape,
    borderRadius: borderRadius,
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      // 같은 색의 투명으로 사라져야 중간에 회색이 끼지 않음
      colors: <Color>[style.highlightColor, style.highlightColor.withAlpha(0)],
      stops: const <double>[0, BsSizes.glassSheenExtent],
    ),
    border: Border.all(color: style.borderColor, width: BsSizes.borderWidth),
  );
}

/// 유리 가장자리 덧그림: 사진·영상 카드 위에 얹어 유리 느낌만 더함 (터치는 통과)
class BsGlassEdge extends StatelessWidget {
  const BsGlassEdge({
    super.key,
    required this.radius,
    this.style = BsGlassStyle.dark,
  });

  final double radius;
  final BsGlassStyle style;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: buildBsGlassEdgeDecoration(
          style: style,
          shape: BoxShape.rectangle,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}
