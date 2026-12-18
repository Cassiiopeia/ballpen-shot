import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 가로 스크롤 줄: 더 넘길 내용이 남은 쪽 끝을 흐리게 해 이어짐을 알린다 (#601)
class BsEdgeFadeScroll extends StatefulWidget {
  const BsEdgeFadeScroll({
    required this.child,
    this.clipBehavior = Clip.hardEdge,
    super.key,
  });

  final Widget child;
  final Clip clipBehavior;

  @override
  State<BsEdgeFadeScroll> createState() => _BsEdgeFadeScrollState();
}

class _BsEdgeFadeScrollState extends State<BsEdgeFadeScroll> {
  final ScrollController _scrollController = ScrollController();
  bool _isStartFaded = false;
  bool _isEndFaded = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_syncEdges);
    // 첫 배치가 끝나야 넘칠지 알 수 있다
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdges());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _syncEdges() {
    if (!mounted || !_scrollController.hasClients) return;
    final ScrollPosition position = _scrollController.position;
    if (!position.hasContentDimensions || !position.hasPixels) return;
    final bool isStartFaded = position.extentBefore > 0;
    final bool isEndFaded = position.extentAfter > 0;
    if (isStartFaded == _isStartFaded && isEndFaded == _isEndFaded) return;
    setState(() {
      _isStartFaded = isStartFaded;
      _isEndFaded = isEndFaded;
    });
  }

  @override
  Widget build(BuildContext context) {
    // 글자 크기·화면 폭이 바뀌어 넘침 여부가 달라질 때도 다시 잰다
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _syncEdges();
        return false;
      },
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: _buildFadeShader,
        child: SingleChildScrollView(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          clipBehavior: widget.clipBehavior,
          child: widget.child,
        ),
      ),
    );
  }

  // 마스크는 알파만 쓰므로 색은 배경색 하나로 불투명·투명만 가른다
  Shader _buildFadeShader(Rect bounds) {
    final Color opaque = BsColors.background;
    final Color clear = BsColors.background.withValues(alpha: 0);
    // 줄이 좁아도 양쪽 흐림이 가운데를 넘지 않게 절반에서 멈춘다
    final double fadeStop = bounds.width <= 0
        ? 0.5
        : math.min(BsSpacing.xl / bounds.width, 0.5);
    return LinearGradient(
      colors: <Color>[
        _isStartFaded ? clear : opaque,
        opaque,
        opaque,
        _isEndFaded ? clear : opaque,
      ],
      stops: <double>[0, fadeStop, 1 - fadeStop, 1],
    ).createShader(bounds);
  }
}
