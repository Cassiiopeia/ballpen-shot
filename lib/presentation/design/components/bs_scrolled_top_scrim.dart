import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 맨 위까지 채운 시트의 스크롤 영역: 내린 뒤에만 위쪽에 바탕색 그늘 (손잡이·닫기 단추와 내용이 겹쳐 보이지 않게)
class BsScrolledTopScrim extends StatefulWidget {
  const BsScrolledTopScrim({super.key, required this.child});

  final Widget child;

  @override
  State<BsScrolledTopScrim> createState() => _BsScrolledTopScrimState();
}

class _BsScrolledTopScrimState extends State<BsScrolledTopScrim> {
  bool _isScrolled = false;

  bool _onScroll(ScrollNotification notification) {
    // 세로 스크롤만 (안쪽 가로 줄은 제외)
    if (notification.metrics.axis != Axis.vertical) return false;
    final bool isScrolled = notification.metrics.pixels > 0;
    if (isScrolled != _isScrolled) setState(() => _isScrolled = isScrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: widget.child,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: BsSizes.scrolledTopScrimHeight,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _isScrolled ? 1 : 0,
              duration: BsMotion.isReduced(context)
                  ? Duration.zero
                  : BsMotion.sheetExit,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // 닫기 단추 높이까지는 거의 불투명
                    stops: <double>[0, 0.7, 1],
                    colors: <Color>[
                      BsColors.background,
                      BsColors.background,
                      BsColors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
