import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 고정 버튼 위 세로 스크롤: 아래에 내용이 남았을 때만 끝을 흐리게 해 이어짐을 알림
/// 마스크라 시트·화면 바탕색과 무관
class BsBottomFade extends StatefulWidget {
  const BsBottomFade({super.key, required this.child});

  final Widget child;

  @override
  State<BsBottomFade> createState() => _BsBottomFadeState();
}

class _BsBottomFadeState extends State<BsBottomFade> {
  bool _hasMoreBelow = false;

  bool _onMetrics(ScrollMetrics metrics) {
    // 세로 스크롤만 (안쪽 가로 줄은 제외)
    if (metrics.axis != Axis.vertical) return false;
    final bool hasMoreBelow = metrics.extentAfter > 0.5;
    if (hasMoreBelow != _hasMoreBelow) {
      setState(() => _hasMoreBelow = hasMoreBelow);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // 첫 배치·글자 크기 변경은 metrics 알림, 손으로 내릴 때는 scroll 알림
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (ScrollMetricsNotification notification) =>
          _onMetrics(notification.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (ScrollUpdateNotification notification) =>
            _onMetrics(notification.metrics),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          // 빌드마다 새 함수 > 흐림 상태가 바뀌면 다시 그림
          shaderCallback: (Rect bounds) => _buildFadeShader(bounds),
          child: widget.child,
        ),
      ),
    );
  }

  // 마스크는 알파만 쓰므로 색은 배경색 하나로 불투명·투명만 가름
  Shader _buildFadeShader(Rect bounds) {
    final double fadeStart = bounds.height <= 0
        ? 1
        : 1 - math.min(BsSpacing.xxl / bounds.height, 0.5);
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[
        BsColors.background,
        BsColors.background,
        _hasMoreBelow
            ? BsColors.background.withValues(alpha: 0)
            : BsColors.background,
      ],
      stops: <double>[0, fadeStart, 1],
    ).createShader(bounds);
  }
}
