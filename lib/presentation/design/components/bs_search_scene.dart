import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_search_painters.dart';

/// 영상에서 공을 찾는 장면: 어두운 무채색 영상을 빛 한 점이 더듬고,
/// 찾으면 점이 순서대로 켜져 선이 되며 제 색으로 밝아짐. 진행률을 꾸며 내지 않음
class BsSearchScene extends StatefulWidget {
  const BsSearchScene({
    super.key,
    required this.image,
    required this.aspectRatio,
    required this.isSearching,
    required this.isFound,
    this.isMirrored = false,
    this.points = const <Offset>[],
    this.paths = const <List<Offset>>[],
    this.buildLine,
  });

  final ImageProvider image;
  // 영상 가로/세로
  final double aspectRatio;
  // 분석이 지금 돌고 있음 (멈춤이면 false)
  final bool isSearching;
  final bool isFound;
  final bool isMirrored;
  // 찾은 점, 타구별 선 표본 (영상 안 비율 좌표, 시간 순서)
  final List<Offset> points;
  final List<List<Offset>> paths;
  // 사용자가 고른 선 모양 (영상 크기를 받음)
  final Widget Function(Size videoSize)? buildLine;

  @override
  State<BsSearchScene> createState() => _BsSearchSceneState();
}

class _BsSearchSceneState extends State<BsSearchScene>
    with TickerProviderStateMixin {
  late final AnimationController _found = AnimationController(
    vsync: this,
    duration: BsMotion.searchFound,
  );
  // 빛이 흐른 시간 (초): 반복 주기 없이 늘어남
  final ValueNotifier<double> _seconds = ValueNotifier<double>(0);
  // Ticker 대신 타이머: 화면 주사율마다 프레임을 만들지 않고 정한 횟수만 다시 그림
  Timer? _lightTimer;
  BsSearchPlates? _plates;
  ImageStream? _imageStream;
  ImageStream? _backdropStream;
  late final ImageStreamListener _imageListener = ImageStreamListener(
    (ImageInfo info, _) => setState(() => _image = info.image),
    onError: (_, _) {},
  );
  late final ImageStreamListener _backdropListener = ImageStreamListener(
    (ImageInfo info, _) => setState(() => _backdrop = info.image),
    onError: (_, _) {},
  );
  ui.Image? _image;
  ui.Image? _backdrop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImages();
    _syncMotion();
  }

  @override
  void didUpdateWidget(BsSearchScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _resolveImages();
    _syncMotion();
  }

  @override
  void dispose() {
    _imageStream?.removeListener(_imageListener);
    _backdropStream?.removeListener(_backdropListener);
    _lightTimer?.cancel();
    _plates?.dispose();
    _found.dispose();
    _seconds.dispose();
    super.dispose();
  }

  void _resolveImages() {
    final ImageConfiguration configuration = createLocalImageConfiguration(
      context,
    );
    final ImageStream imageStream = widget.image.resolve(configuration);
    if (imageStream.key == _imageStream?.key) return;
    _imageStream?.removeListener(_imageListener);
    _backdropStream?.removeListener(_backdropListener);
    _imageStream = imageStream..addListener(_imageListener);
    _backdropStream = ResizeImage(
      widget.image,
      width: BsSizes.searchBackdropDecodeWidth,
    ).resolve(configuration)..addListener(_backdropListener);
  }

  void _syncMotion() {
    final bool isReduced = BsMotion.isReduced(context);
    final bool shouldMoveLight =
        widget.isSearching &&
        !widget.isFound &&
        !isReduced &&
        TickerMode.of(context);
    if (!shouldMoveLight) {
      _lightTimer?.cancel();
      _lightTimer = null;
    } else {
      _lightTimer ??= Timer.periodic(
        BsMotion.searchLightStep,
        (_) => _seconds.value +=
            BsMotion.searchLightStep.inMicroseconds /
            Duration.microsecondsPerSecond,
      );
    }
    if (!widget.isFound) {
      _found.value = 0;
    } else if (isReduced) {
      _found.value = 1;
    } else if (!_found.isAnimating && _found.value == 0) {
      _found.forward();
    }
  }

  /// 장면 두 장은 크기·영상이 바뀔 때만 다시 만듦
  BsSearchPlates _toPlates(ui.Image image, ui.Image backdrop, Size size) {
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final BsSearchPlates? plates = _plates;
    if (plates != null &&
        plates.image == image &&
        plates.size == size &&
        plates.pixelRatio == pixelRatio) {
      return plates;
    }
    plates?.dispose();
    return _plates = BsSearchPlates(
      image: image,
      backdrop: backdrop,
      aspectRatio: widget.aspectRatio,
      size: size,
      pixelRatio: pixelRatio,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ui.Image? image = _image;
    final ui.Image? backdrop = _backdrop;
    if (image == null || backdrop == null) return const SizedBox.expand();
    final Widget scene = AnimatedBuilder(
      animation: _found,
      builder: (BuildContext context, Widget? child) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            _buildLayers(image, backdrop, constraints.biggest),
      ),
    );
    return widget.isMirrored
        ? Transform.flip(flipX: true, child: scene)
        : scene;
  }

  Widget _buildLayers(ui.Image image, ui.Image backdrop, Size size) {
    final double found = _found.value;
    // 찾는 순서: 점(0~55%) > 선(40~85%) > 점 사라짐(85~100%), 색은 처음부터 85%까지
    double phase(double start, double end) =>
        ((found - start) / (end - start)).clamp(0, 1);
    final Rect video = toContainedRect(size, widget.aspectRatio);
    final BsSearchPlates plates = _toPlates(image, backdrop, size);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // 빛이 움직여도 바탕은 다시 그리지 않음
        RepaintBoundary(
          child: CustomPaint(
            painter: BsSearchBasePainter(
              plates: plates,
              colorAmount: BsMotion.curve.transform(phase(0, 0.85)),
            ),
          ),
        ),
        // 다 봤는데 못 찾으면 빛만 조용히 꺼짐
        TweenAnimationBuilder<double>(
          tween: Tween<double>(
            end: widget.isSearching && !widget.isFound ? 1 : 0,
          ),
          duration: BsMotion.resolve(context, BsMotion.searchSceneSwap),
          builder: (BuildContext context, double strength, Widget? child) =>
              RepaintBoundary(
                child: CustomPaint(
                  painter: BsSearchLightPainter(
                    plates: plates,
                    aspectRatio: widget.aspectRatio,
                    seconds: _seconds,
                    strength: strength,
                  ),
                ),
              ),
        ),
        if (widget.isFound)
          Positioned.fromRect(
            rect: video,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (widget.buildLine case final buildLine?)
                  ClipPath(
                    clipper: BsPathRevealClipper(
                      paths: widget.paths,
                      progress: phase(0.4, 0.85),
                    ),
                    child: buildLine(video.size),
                  ),
                CustomPaint(
                  painter: BsSearchPointsPainter(
                    points: widget.points,
                    progress: phase(0, 0.55),
                    opacity: 1 - phase(0.85, 1),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
