import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_gesture_mode.dart';
import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_reveal_controller.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 캔버스 제스처 층: 탭(점 추가·선택), 손잡이 끌기(점 이동), 길게 누르기(삭제), 두 손가락(확대·이동)
/// 확대·반전 밖(뷰포트 좌표)에서 받아 CanvasViewTransform으로 변환. 점 조작은 정지 상태에서만
/// 손잡이가 숨어 있으면 점·곡선 탭/길게 누르기는 손잡이 꺼내기만 함 (보이지 않는 점은 잡거나 지우지 않음)
class EditorCanvasGestureLayer extends ConsumerStatefulWidget {
  const EditorCanvasGestureLayer({
    super.key,
    required this.playback,
    required this.canvasZoom,
    required this.isPointDragging,
    required this.handleReveal,
  });

  final EditorPlayback playback;
  final ValueNotifier<CanvasZoom> canvasZoom;

  // 손잡이 층의 확대 링 표시용
  final ValueNotifier<bool> isPointDragging;

  // 손잡이 노출: 편집 동작마다 다시 꺼냄
  final PointHandleRevealController handleReveal;

  @override
  ConsumerState<EditorCanvasGestureLayer> createState() =>
      _EditorCanvasGestureLayerState();
}

class _EditorCanvasGestureLayerState
    extends ConsumerState<EditorCanvasGestureLayer> {
  // 손잡이 판정 반경 (터치 대상 44 기준, 화면 거리)
  static const double _handleHitRadius = BsSizes.touchTarget / 2;

  Size _viewportSize = Size.zero;
  int _activePointerCount = 0;
  // 첫 손가락이 닿은 순간의 손잡이 (없으면 null)
  int? _pressedPointIndex;
  int? _draggingPointIndex;
  // 닿은 위치에서 손잡이 중심까지 (드래그 시작 시 점이 튀지 않게 유지)
  Offset _grabOffset = Offset.zero;
  CanvasGestureMode _gestureMode = CanvasGestureMode.none;
  // 직전 갱신의 누적 배율 (갱신마다 배율 변화분만 적용)
  double _previousGestureScale = 1;

  EditorNotifier get _editorNotifier => ref.read(editorProvider.notifier);
  List<TrajectoryPoint> get _points => ref.read(editorProvider).points;
  bool get _canEditPoints => !widget.playback.isPlaying.value;
  bool get _isHandleVisible => widget.handleReveal.value;

  CanvasViewTransform get _viewTransform => CanvasViewTransform(
    viewportSize: _viewportSize,
    zoom: widget.canvasZoom.value,
    isMirrored: ref.read(editorProvider).isMirrored,
  );

  /// 보이는 손잡이 중 터치 위치의 점 번호 (손잡이가 숨어 있으면 null)
  int? _findPointIndexAt(Offset viewportPosition) {
    if (!_canEditPoints || !_isHandleVisible) return null;
    return _viewTransform.findNearestPointIndex(
      points: _points,
      viewportPosition: viewportPosition,
      hitRadius: _handleHitRadius,
    );
  }

  /// 손가락 닿음: 첫 손가락만 손잡이 판정, 두 번째부터는 점 이동 후보 해제
  void _onPointerDown(PointerDownEvent event) {
    _activePointerCount++;
    _pressedPointIndex = _activePointerCount == 1
        ? _findPointIndexAt(event.localPosition)
        : null;
    final int? pressedPointIndex = _pressedPointIndex;
    if (pressedPointIndex == null) return;
    _grabOffset =
        _viewTransform.toViewportPosition(_points[pressedPointIndex].position) -
        event.localPosition;
  }

  void _onPointerReleased(PointerEvent event) {
    _activePointerCount = math.max(0, _activePointerCount - 1);
  }

  /// 손잡이가 숨어 있을 때 점·곡선 위 터치인지
  bool _isHiddenTrajectoryTouched(Offset viewportPosition) {
    if (_isHandleVisible) return false;
    final EditorState editorState = ref.read(editorProvider);
    return _viewTransform.isNearTrajectory(
      points: editorState.points,
      curveSamples: editorState.curve.samples,
      viewportPosition: viewportPosition,
      hitRadius: _handleHitRadius,
    );
  }

  /// 숨은 곡선 탭: 손잡이 꺼내기 / 손잡이 탭: 그 시각으로 이동 + 선택 / 빈 곳 탭: 현재 시각에 점 추가
  void _onTapUp(TapUpDetails details) {
    if (!_canEditPoints) return;
    final bool isRevealOnly = _isHiddenTrajectoryTouched(details.localPosition);
    widget.handleReveal.reveal();
    if (isRevealOnly) return;
    final int? tappedPointIndex = _findPointIndexAt(details.localPosition);
    if (tappedPointIndex == null) {
      _editorNotifier.addOrReplacePoint(
        widget.playback.position.value,
        _viewTransform.toNormalizedPosition(details.localPosition),
      );
      return;
    }
    _editorNotifier.selectPoint(tappedPointIndex);
    widget.playback.seekTo(_points[tappedPointIndex].time);
  }

  /// 숨은 곡선 길게 누르기: 손잡이 꺼내기 / 손잡이 길게 누르기: 점 삭제
  void _onLongPressStart(LongPressStartDetails details) {
    if (!_canEditPoints) return;
    if (_isHiddenTrajectoryTouched(details.localPosition)) {
      widget.handleReveal.reveal();
      HapticFeedback.selectionClick();
      return;
    }
    final int? pressedPointIndex = _findPointIndexAt(details.localPosition);
    if (pressedPointIndex == null) return;
    widget.handleReveal.reveal();
    _editorNotifier.removePoint(pressedPointIndex);
    HapticFeedback.mediumImpact();
  }

  /// 끌기 시작 (손가락 수가 바뀌면 끝 > 시작이 다시 옴)
  void _onScaleStart(ScaleStartDetails details) {
    final int? pressedPointIndex = _pressedPointIndex;
    _gestureMode = CanvasGestureMode.resolve(
      pointerCount: details.pointerCount,
      hasPressedPoint: pressedPointIndex != null,
      isZoomed: widget.canvasZoom.value.isZoomed,
    );
    _previousGestureScale = 1;
    if (_gestureMode != CanvasGestureMode.movePoint) return;
    _draggingPointIndex = pressedPointIndex;
    _editorNotifier.beginPointDrag(pressedPointIndex!);
    widget.isPointDragging.value = true;
    widget.handleReveal.hold();
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    switch (_gestureMode) {
      case CanvasGestureMode.none:
        return;
      case CanvasGestureMode.movePoint:
        _editorNotifier.movePoint(
          _draggingPointIndex!,
          _viewTransform.toNormalizedPosition(
            details.localFocalPoint + _grabOffset,
          ),
        );
      case CanvasGestureMode.transformCanvas:
        widget.canvasZoom.value = widget.canvasZoom.value.transformedBy(
          focalPoint: details.localFocalPoint,
          scaleFactor: details.scale / _previousGestureScale,
          focalPointDelta: details.focalPointDelta,
          viewportSize: _viewportSize,
        );
        _previousGestureScale = details.scale;
    }
  }

  void _onScaleEnd(ScaleEndDetails details) {
    if (_gestureMode == CanvasGestureMode.transformCanvas) {
      widget.canvasZoom.value = widget.canvasZoom.value.settled();
    }
    _gestureMode = CanvasGestureMode.none;
    _pressedPointIndex = null;
    _draggingPointIndex = null;
    widget.isPointDragging.value = false;
    widget.handleReveal.release();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _viewportSize = constraints.biggest;
        return Listener(
          onPointerDown: _onPointerDown,
          onPointerUp: _onPointerReleased,
          onPointerCancel: _onPointerReleased,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTapUp,
            onLongPressStart: _onLongPressStart,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
          ),
        );
      },
    );
  }
}
