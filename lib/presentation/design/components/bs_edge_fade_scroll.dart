import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 스크롤 줄(기본 가로, 세로 가능): 더 넘길 내용이 남은 쪽 끝을 흐리게 해 이어짐을 알린다 (#601)
class BsEdgeFadeScroll extends StatefulWidget {
  const BsEdgeFadeScroll({
    required this.child,
    this.clipBehavior = Clip.hardEdge,
    this.initialOffset = 0,
    this.scrollDirection = Axis.horizontal,
    super.key,
  });

  final Widget child;
  final Clip clipBehavior;
  // 처음 위치 (고른 항목을 화면 안에). 늦게 도착한 값은 손대기 전에만 따라감
  final double initialOffset;
  final Axis scrollDirection;

  @override
  State<BsEdgeFadeScroll> createState() => _BsEdgeFadeScrollState();
}

class _BsEdgeFadeScrollState extends State<BsEdgeFadeScroll> {
  late final ScrollController _scrollController = ScrollController(
    initialScrollOffset: widget.initialOffset,
  );
  bool _isStartFaded = false;
  bool _isEndFaded = false;
  bool _isTouched = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_syncEdges);
    // 첫 배치가 끝나야 넘칠지 알 수 있다
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdges());
  }

  @override
  void didUpdateWidget(BsEdgeFadeScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isTouched && widget.initialOffset != oldWidget.initialOffset) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToInitial());
    }
  }

  void _jumpToInitial() {
    if (!mounted || _isTouched || !_scrollController.hasClients) return;
    _scrollController.jumpTo(
      widget.initialOffset.clamp(0, _scrollController.position.maxScrollExtent),
    );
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
      child: Listener(
        onPointerDown: (_) => _isTouched = true,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          // 빌드마다 새 함수 > 흐림 상태가 바뀌면 다시 그림 (같은 메서드 참조는 다시 그리지 않음)
          shaderCallback: (Rect bounds) => _buildFadeShader(bounds),
          child: SingleChildScrollView(
            controller: _scrollController,
            scrollDirection: widget.scrollDirection,
            clipBehavior: widget.clipBehavior,
            child: widget.child,
          ),
        ),
      ),
    );
  }

  // 마스크는 알파만 쓰므로 색은 배경색 하나로 불투명·투명만 가른다
  Shader _buildFadeShader(Rect bounds) {
    final Color opaque = BsColors.background;
    final Color clear = BsColors.background.withValues(alpha: 0);
    // 줄이 좁아도 양쪽 흐림이 가운데를 넘지 않게 절반에서 멈춘다
    final bool isHorizontal = widget.scrollDirection == Axis.horizontal;
    final double extent = isHorizontal ? bounds.width : bounds.height;
    final double fadeStop = extent <= 0
        ? 0.5
        : math.min(BsSpacing.xl / extent, 0.5);
    return LinearGradient(
      begin: isHorizontal ? Alignment.centerLeft : Alignment.topCenter,
      end: isHorizontal ? Alignment.centerRight : Alignment.bottomCenter,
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

/// 가로 줄의 고른 항목: 처음 보일 때와 새로 골랐을 때 흐림 폭 바깥의 보이는 자리로 스크롤 (#813)
class BsScrollRevealTarget extends StatefulWidget {
  const BsScrollRevealTarget({
    required this.isSelected,
    required this.child,
    super.key,
  });

  final bool isSelected;
  final Widget child;

  @override
  State<BsScrollRevealTarget> createState() => _BsScrollRevealTargetState();
}

class _BsScrollRevealTargetState extends State<BsScrollRevealTarget> {
  @override
  void initState() {
    super.initState();
    // 처음에는 움직임 없이 제자리로
    if (widget.isSelected) _revealAfterLayout(isAnimated: false);
  }

  @override
  void didUpdateWidget(BsScrollRevealTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected && !oldWidget.isSelected) {
      _revealAfterLayout(isAnimated: true);
    }
  }

  void _revealAfterLayout({required bool isAnimated}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reveal(isAnimated: isAnimated);
    });
  }

  /// 가장 가까운 가로 스크롤만 움직임 (바깥 세로 스크롤은 그대로)
  void _reveal({required bool isAnimated}) {
    final ScrollableState? scrollable = Scrollable.maybeOf(
      context,
      axis: Axis.horizontal,
    );
    final RenderObject? target = context.findRenderObject();
    if (scrollable == null || target == null) return;
    final ScrollPosition position = scrollable.position;
    final RenderAbstractViewport viewport = RenderAbstractViewport.of(target);
    // 왼쪽 끝에 맞춘 위치, 오른쪽 끝에 맞춘 위치 (흐림 폭만큼 안쪽)
    final double startAligned =
        viewport.getOffsetToReveal(target, 0).offset - BsSpacing.xl;
    final double endAligned =
        viewport.getOffsetToReveal(target, 1).offset + BsSpacing.xl;
    final double wantedOffset = math.max(
      math.min(position.pixels, startAligned),
      endAligned,
    );
    final double offset = wantedOffset.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (offset == position.pixels) return;
    position.moveTo(
      offset,
      duration: isAnimated
          ? BsMotion.resolve(context, BsMotion.tabSlide)
          : Duration.zero,
      curve: BsMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
