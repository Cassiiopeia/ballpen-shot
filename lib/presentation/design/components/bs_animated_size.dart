import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';

/// 내용 높이 변화를 부드럽게: 시스템 '동작 줄이기'면 바로 바뀜
/// 길이 0인 AnimatedSize는 레이아웃 중 다시 레이아웃을 요청해 assert가 나므로 아예 쓰지 않음
class BsAnimatedSize extends StatelessWidget {
  const BsAnimatedSize({
    super.key,
    required this.child,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    if (BsMotion.isReduced(context)) return child;
    return AnimatedSize(
      duration: BsMotion.normal,
      curve: BsMotion.curve,
      alignment: alignment,
      child: child,
    );
  }
}
