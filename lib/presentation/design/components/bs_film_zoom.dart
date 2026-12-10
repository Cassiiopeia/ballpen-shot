import 'dart:async';
import 'dart:ui';

import 'package:flutter/animation.dart';

import '../tokens/bs_haptics.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';

/// 필름이 놓인 자리: 줄 안 왼쪽 위치와 전체 길이 (논리 픽셀)
typedef BsFilmViewport = ({double left, double width});

/// 필름 손잡이 잡기: 잡은 동안 필름 고정 > 멈춰 있으면 그 자리를 중심으로 확대 > 놓으면 제자리로
/// 손잡이는 손가락과 처음 간격을 유지한 채 따라감 (확대 중에는 같은 거리에 더 짧은 시간)
class BsFilmHandleGrab {
  BsFilmHandleGrab({
    required TickerProvider tickerProvider,
    required VoidCallback onChanged,
  }) : _zoom = AnimationController(
         vsync: tickerProvider,
         duration: BsMotion.slow,
       ),
       _settle = AnimationController(
         vsync: tickerProvider,
         duration: BsMotion.normal,
       ) {
    _zoom.addListener(onChanged);
    _settle.addListener(onChanged);
  }

  // 멈춤으로 보지 않는 손가락 이동 (한 번의 갱신 기준)
  static const double _holdSlopPixels = 1.5;

  final AnimationController _zoom;
  final AnimationController _settle;
  Timer? _holdTimer;
  bool? _isStart;
  double _anchorProgress = 0;
  double _anchorX = 0;
  double _grabOffset = 0;
  double _progress = 0;
  double _filmWidth = 0;
  BsFilmViewport? _releasedViewport;
  bool _hasZoomed = false;

  /// 잡은 손잡이 (true 시작, false 끝, null 없음)
  bool? get isStart => _isStart;

  /// 직전 잡기에서 확대했는지 (손을 뗀 탭을 위치 이동으로 처리하지 않음)
  bool get hasZoomed => _hasZoomed;

  /// 필름 높이: 확대한 만큼 커짐
  double get filmHeight =>
      lerpDouble(BsSizes.filmHeight, BsSizes.zoomedFilmHeight, _zoomValue)!;

  double get _zoomValue => BsMotion.curve.transform(_zoom.value);

  /// 지금 그릴 필름 자리 (centered: 재생 위치가 가운데 선에 오는 평소 자리)
  BsFilmViewport resolve(BsFilmViewport centered) {
    if (_isStart != null) return _heldViewport();
    final BsFilmViewport? released = _releasedViewport;
    if (released == null || _settle.value == 0) return centered;
    final double amount = BsMotion.curve.transform(_settle.value);
    return (
      left: lerpDouble(centered.left, released.left, amount)!,
      width: lerpDouble(centered.width, released.width, amount)!,
    );
  }

  BsFilmViewport _heldViewport() {
    final double width =
        _filmWidth * lerpDouble(1, BsSizes.filmZoomScale, _zoomValue)!;
    return (left: _anchorX - _anchorProgress * width, width: width);
  }

  void grab({
    required bool isStart,
    required double pointerX,
    required double handleProgress,
    required BsFilmViewport viewport,
  }) {
    _isStart = isStart;
    _hasZoomed = false;
    _settle.value = 0;
    _filmWidth = viewport.width;
    _progress = handleProgress;
    _anchorProgress = handleProgress;
    _anchorX = viewport.left + handleProgress * viewport.width;
    _grabOffset = pointerX - _anchorX;
    _restartHoldTimer();
  }

  /// 손가락 이동 > 손잡이 자리 (0..1)
  double moveTo(double pointerX, double deltaX) {
    if (!_hasZoomed && deltaX.abs() > _holdSlopPixels) _restartHoldTimer();
    final BsFilmViewport viewport = _heldViewport();
    _progress = ((pointerX - _grabOffset - viewport.left) / viewport.width)
        .clamp(0, 1);
    return _progress;
  }

  void release() {
    _holdTimer?.cancel();
    if (_isStart == null) return;
    _releasedViewport = _heldViewport();
    _isStart = null;
    _zoom.value = 0;
    _settle.reverse(from: 1);
  }

  void _restartHoldTimer() {
    _holdTimer?.cancel();
    _holdTimer = Timer(BsMotion.filmZoomHold, () {
      // 지금 손잡이 자리를 확대 중심으로 (확대해도 손잡이가 움직이지 않음)
      final BsFilmViewport viewport = _heldViewport();
      _anchorX = viewport.left + _progress * viewport.width;
      _anchorProgress = _progress;
      _hasZoomed = true;
      BsHaptics.light();
      _zoom.forward(from: 0);
    });
  }

  void dispose() {
    _holdTimer?.cancel();
    _zoom.dispose();
    _settle.dispose();
  }
}
