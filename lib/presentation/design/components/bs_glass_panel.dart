import 'dart:ui';

import 'package:flutter/widgets.dart';

import '../tokens/bs_glass.dart';
import '../tokens/bs_spacing.dart';

/// 바닥에 붙은 유리 판 (#309): 뒤 화면 흐림 > 채도 올림·어둡게 + 위 가장자리 반사광, 위쪽 모서리만 둥금
/// 불투명 대체 조건 2개: 고대비 설정, canUseBlur false (호출부 판단: 메모리 낮은 기기 등). 내용은 자르지 않음
/// 뒤 흐림은 앱에서 이 파일만 씀 (규칙 no-direct-backdrop-filter)
class BsGlassPanel extends StatelessWidget {
  const BsGlassPanel({super.key, required this.child, this.canUseBlur = true});

  final Widget child;
  final bool canUseBlur;

  static const BorderRadius _topCorners = BorderRadius.vertical(
    top: Radius.circular(BsGlass.topCornerRadius),
  );

  @override
  Widget build(BuildContext context) {
    final bool shouldUseOpaqueFill =
        !canUseBlur || MediaQuery.highContrastOf(context);
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: _topCorners,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  if (shouldUseOpaqueFill)
                    const ColoredBox(color: BsGlass.opaqueFill)
                  else
                    _buildFrostedBackdrop(),
                  _buildEdgeHighlight(),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }

  /// 뒤 화면 흐림 > 색 보정 (판 크기만큼만 읽음)
  Widget _buildFrostedBackdrop() {
    return BackdropFilter(
      filter: ImageFilter.compose(
        outer: BsGlass.backdropColorFilter,
        inner: ImageFilter.blur(
          sigmaX: BsGlass.blurSigma,
          sigmaY: BsGlass.blurSigma,
        ),
      ),
      child: const SizedBox.expand(),
    );
  }

  /// 위 가장자리 1px 반사광 (둥근 모서리에서 잘림)
  Widget _buildEdgeHighlight() {
    return const Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: double.infinity,
        height: BsSizes.borderWidth,
        child: ColoredBox(color: BsGlass.edgeHighlight),
      ),
    );
  }
}
