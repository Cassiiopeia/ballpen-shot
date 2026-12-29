import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_empty_space_action.dart';
import 'package:ballpen_shot/features/editor/application/canvas_gesture_mode.dart';
import 'package:ballpen_shot/features/editor/application/canvas_handle_points.dart';
import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_target_editing.dart';
import 'package:ballpen_shot/features/editor/application/frame_swipe_scrubber.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/editor/application/point_add_notifier.dart';
import 'package:ballpen_shot/features/editor/application/point_add_from_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_canvas_gesture_helpers.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 빈 곳 탭 처리: 뷰포트 위치·크기, 이 탭으로 재생·정지해도 되는지 > 화면이 탭을 썼으면 true
typedef EmptyVideoTapHandler =
    bool Function(
      Offset viewportPosition,
      Size viewportSize, {
      required bool canTogglePlayback,
    });

/// 캔버스 제스처 층: 선 탭(타구 선택), 손잡이 탭(점 선택), 빈 곳 탭(선택 해제·첫 점·재생과 정지), 손잡이 끌기(점 이동 + 확대경 초점), 두 손가락(확대·이동), 확대 안 한 빈 곳 좌우 밀기(프레임 넘기기)
/// 착지 손잡이는 영상 밖에 있어도 뷰포트 안 자리에서 잡힘 (#312)
/// 길게 누르기: 손잡이 위 > 점 선택 + 확대경, 이어서 끌기 (옮기지 않으면 점 위 X, #371), 선 위 > 타구 선택, 빈 곳 > 선택한 타구에 점 추가
/// 점 끌기는 손을 모두 떼거나 취소되거나 앱이 비활성이 되면 끝 (확대경이 남지 않게, #362)
/// 확대·반전 밖(뷰포트 좌표)에서 받아 CanvasViewTransform으로 변환. 편집 조작은 정지 상태이고 선이 보일 때만
class EditorCanvasGestureLayer extends ConsumerStatefulWidget {
  const EditorCanvasGestureLayer({
    super.key,
    required this.playback,
    required this.canvasZoom,
    required this.isPointDragging,
    required this.dragFocalPoint,
    required this.videoAspectRatio,
    this.onEmptySpaceTapped,
  });

  final EditorPlayback playback;
  // 영상 가로/세로 (착지를 옮길 때 3D 탄도 다시 맞춤의 화면 크기)
  final double videoAspectRatio;
  final ValueNotifier<CanvasZoom> canvasZoom;

  // 점 끄는 중 (손잡이 층·영상 위 겹침 표시용)
  final ValueNotifier<bool> isPointDragging;
  // 끄는 점의 뷰포트 위치 (확대경 초점, 끌지 않으면 null, #316)
  final ValueNotifier<Offset?> dragFocalPoint;
  // 빈 곳 탭을 화면이 먼저 쓰는지 (두 번 탭 확대, 시트 닫기, 재생·정지), true면 선택 해제 안 함 (첫 점 찍기는 그대로)
  final EmptyVideoTapHandler? onEmptySpaceTapped;

  @override
  ConsumerState<EditorCanvasGestureLayer> createState() =>
      _EditorCanvasGestureLayerState();
}

class _EditorCanvasGestureLayerState
    extends ConsumerState<EditorCanvasGestureLayer> {
  // 손잡이 판정 반경 (화면 거리, 확대해도 일정)
  static const double _handleHitRadius = BsSizes.handleHitRadius;
  // 선 판정 반경: 손가락 반경 (화면 거리, 확대해도 일정)
  static const double _flightHitRadius = 24;
  static const double _holdJitterPixels = 4; // 길게 누른 채 이 안의 흔들림은 무시

  Size _viewportSize = Size.zero;
  int _activePointerCount = 0;
  int? _pressedPointIndex; // 첫 손가락이 닿은 손잡이 (없으면 null)
  bool _isPressOnLandingKnob = false; // 길게 눌러도 삭제 X 없음
  // 첫 손가락이 닿은 자리 (점 추가 중 선에서 시작한 끌기 판정)
  Offset _pressedPosition = Offset.zero;
  int? _draggingPointIndex;
  // 끌기 시작 상태(되돌리기 기록)를 남겼는지: 처음 옮길 때 한 번
  bool _hasRecordedPointDrag = false;
  // 길게 누르고 아직 옮기지 않은 손잡이
  int? _heldPointIndex;
  // 닿은 위치에서 손잡이 중심까지 (드래그 시작 시 점이 튀지 않게 유지)
  Offset _grabOffset = Offset.zero;
  CanvasGestureMode _gestureMode = CanvasGestureMode.none;
  // 직전 갱신의 누적 배율 (갱신마다 배율 변화분만 적용)
  double _previousGestureScale = 1;
  bool _hasUsedMultiplePointers = false; // 손을 모두 떼기 전 두 손가락이 닿음
  late final FrameSwipeScrubber _frameScrubber = FrameSwipeScrubber(
    playback: widget.playback,
    pixelsPerFrame: BsSizes.frameSwipePixels,
  );

  late final AppLifecycleListener _lifecycleListener;

  // 편집을 반복해도 같은 설명이 영상을 계속 가리지 않도록 화면당 한 번
  bool _hasShownAddHint = false;
  bool _hasShownSpeedHint = false;

  EditorNotifier get _editorNotifier => ref.read(editorProvider.notifier);
  Duration get _displayTime => widget.playback.position.value;
  // 재생 중·선 숨기기 중에는 보이지 않는 선을 건드리지 않게 편집 조작 막음 (확대·이동은 그대로)
  bool get _canEditPoints =>
      !widget.playback.isPlaying.value &&
      ref.read(editorProvider).isTrajectoryVisible;

  // 기록 탭 타깃 손잡이: 끌기만 (점 선택 없음)
  bool get _isTargetEditing =>
      EditorTargetEditing.isActive(ref.read(editorProvider));

  // 선택한 타구의 손잡이 자리 (지금 프레임의 화면 좌표, 착지·타깃은 뷰포트 안으로 당긴 자리)
  List<TrajectoryPoint> get _points => canvasHandlePoints(
    editorState: ref.read(editorProvider),
    viewTransform: _viewTransform,
    displayTime: _displayTime,
    edgeMarginPixels: _handleHitRadius,
  );

  CanvasViewTransform get _viewTransform => CanvasViewTransform(
    viewportSize: _viewportSize,
    zoom: widget.canvasZoom.value,
    isMirrored: ref.read(editorProvider).isMirrored,
  );

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onInactive: _finishPointDrag);
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  /// 선택한 타구의 손잡이 중 터치 위치의 점 번호 (착지 손잡이 우선)
  int? _findPointIndexAt(Offset viewportPosition) {
    if (!_canEditPoints) return null;
    final int? knobPointIndex = takeLandingKnobAt(
      ref,
      _viewTransform,
      widget.playback,
      viewportPosition,
    );
    _isPressOnLandingKnob = knobPointIndex != null;
    if (knobPointIndex != null) return knobPointIndex;
    return _viewTransform.findNearestPointIndex(
      points: _points,
      viewportPosition: viewportPosition,
      hitRadius: _handleHitRadius,
      hasHandle: _isTargetEditing
          ? null
          : ref.read(editorProvider).selectedFlight?.hasPointHandle,
    );
  }

  /// 손가락 닿음: 첫 손가락만 손잡이 판정, 두 번째부터는 점 이동 후보 해제 + 프레임 넘기기 막음
  void _onPointerDown(PointerDownEvent event) {
    _activePointerCount++;
    if (_activePointerCount == 1) {
      _hasUsedMultiplePointers = false;
      _pressedPosition = event.localPosition;
    }
    if (_activePointerCount > 1) {
      _hasUsedMultiplePointers = true;
      // 길게 눌러 끄는 중에는 두 번째 손가락이 끌기를 끝내지 않아 여기서 끝냄
      _finishPointDrag();
    }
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
    if (_activePointerCount == 0) _finishPointDrag();
  }

  /// 점 끌기 시작 (바로 끌기·길게 누르기 공통): 점 선택 > 끌기 표시·확대경
  void _startPointDrag(int pointIndex, Offset viewportPosition) {
    _gestureMode = CanvasGestureMode.movePoint;
    _draggingPointIndex = pointIndex;
    _hasRecordedPointDrag = false;
    if (!_isTargetEditing) {
      _editorNotifier.selectPoint(pointIndex);
      _editorNotifier.prepareLandingDrag(
        pointIndex,
        videoAspectRatio: widget.videoAspectRatio,
      );
    }
    widget.isPointDragging.value = true;
    final Offset focus = viewportPosition + _grabOffset; // 손잡이는 확대경 없음
    widget.dragFocalPoint.value = _isPressOnLandingKnob ? null : focus;
  }

  /// 끄는 점을 손가락 위치로 (처음 옮길 때 되돌리기 기록)
  void _dragPointTo(Offset viewportPosition) {
    final Offset draggedPosition = viewportPosition + _grabOffset;
    widget.dragFocalPoint.value = _isPressOnLandingKnob
        ? null
        : draggedPosition;
    if (!_hasRecordedPointDrag) {
      _hasRecordedPointDrag = true;
      if (_isTargetEditing) {
        _editorNotifier.recordUndoPoint();
      } else {
        _editorNotifier.beginPointDrag(_draggingPointIndex!);
      }
    }
    if (_isTargetEditing) {
      EditorTargetEditing.moveTarget(
        _editorNotifier,
        ref.read(editorProvider),
        _viewTransform.toNormalizedPosition(draggedPosition),
        displayTime: _displayTime,
      );
      return;
    }
    _editorNotifier.movePoint(
      _draggingPointIndex!,
      _viewTransform.toNormalizedPosition(draggedPosition),
      displayTime: _displayTime,
      videoAspectRatio: widget.videoAspectRatio,
    );
  }

  /// 점 끌기 끝 (끄는 중이 아니면 아무 일 없음): 확대경·끌기 표시 해제 > 꼬리 끌기 상태 정리
  void _finishPointDrag() {
    if (_gestureMode != CanvasGestureMode.movePoint) return;
    _gestureMode = CanvasGestureMode.none;
    _draggingPointIndex = null;
    widget.isPointDragging.value = false;
    // 놓은 점이 아래쪽 절반이면 안내를 위쪽에 띄움
    final Offset? releasedPosition = widget.dragFocalPoint.value;
    final bool isReleasedInLowerHalf =
        releasedPosition != null &&
        releasedPosition.dy > (context.size?.height ?? 0) / 2;
    widget.dragFocalPoint.value = null;
    // 착지 끌기는 속도가 유지돼 속도 안내 대상이 아님
    final bool isLandingDrag = _editorNotifier.tailDrag.isLandingDrag;
    _editorNotifier.endPointDrag();
    if (_hasRecordedPointDrag &&
        !isLandingDrag &&
        !_isTargetEditing &&
        !_hasShownSpeedHint) {
      _hasShownSpeedHint = tryShowCanvasHint(
        ref,
        EditorNoticeKind.speedChangesWithSpacing,
        isAtTop: isReleasedInLowerHalf,
      );
    }
  }

  /// 터치 위치에서 가장 가까운 타구 번호 (선 반경 안, 없으면 null)
  int? _findFlightIndexAt(Offset viewportPosition) {
    if (!_canEditPoints) return null;
    return _viewTransform.findNearestFlightIndex(
      flights: ref.read(editorProvider).flights,
      viewportPosition: viewportPosition,
      hitRadius: _flightHitRadius,
      displayTime: _displayTime,
    );
  }

  /// 손잡이 탭: 그 시각으로 이동 + 점 선택 / 점 추가 중: 그 밖의 모든 곳에 점 추가 / 선 탭: 타구 선택 / 빈 곳 탭: 첫 점 또는 화면 우선(시트 닫기·재생과 정지) > 선택 해제
  void _onTapUp(TapUpDetails details) {
    if (!_canEditPoints) {
      widget.onEmptySpaceTapped?.call(
        details.localPosition,
        _viewportSize,
        canTogglePlayback: true,
      );
      return;
    }
    final int? tappedPointIndex = _findPointIndexAt(details.localPosition);
    if (tappedPointIndex != null && _isTargetEditing) return;
    if (tappedPointIndex != null) {
      _editorNotifier.selectPoint(tappedPointIndex);
      widget.playback.seekTo(_points[tappedPointIndex].time);
      return;
    }
    // 점 추가 중: 점 손잡이가 아닌 곳은 모두 점 추가 (선을 보고 누르면 그 자리의 시각)
    if (_addingFlight != null) {
      _addPointFromButton(details.localPosition);
      return;
    }
    final int? tappedFlightIndex = _findFlightIndexAt(details.localPosition);
    if (tappedFlightIndex != null) {
      _editorNotifier.selectFlight(tappedFlightIndex);
      if (!_hasShownAddHint &&
          !_isTargetEditing &&
          !ref.read(impactPickProvider).isPlacingPoints) {
        _hasShownAddHint = tryShowCanvasHint(
          ref,
          EditorNoticeKind.longPressToAddPoint,
        );
      }
      return;
    }
    final CanvasEmptySpaceAction emptySpaceAction =
        CanvasEmptySpaceAction.resolveTap(
          ref.read(editorProvider),
          isPlacingPoints: ref.read(impactPickProvider).isPlacingPoints,
        );
    // 점 찍기는 편집이 우선, 그 외(선택 해제·없음)는 화면 우선
    if (emptySpaceAction != CanvasEmptySpaceAction.addPoint &&
        (widget.onEmptySpaceTapped?.call(
              details.localPosition,
              _viewportSize,
              canTogglePlayback:
                  emptySpaceAction == CanvasEmptySpaceAction.none,
            ) ??
            false)) {
      return;
    }
    switch (emptySpaceAction) {
      case CanvasEmptySpaceAction.deselectFlight:
        _editorNotifier.selectFlight(null);
      case CanvasEmptySpaceAction.addPoint:
        _addPointAt(details.localPosition);
      case CanvasEmptySpaceAction.none:
        return;
    }
  }

  /// 손잡이 길게 누르기: 끌기 시작 + 햅틱, 옮기지 않으면 점 위 X / 선 길게 누르기: 타구 선택 + 햅틱 / 빈 곳 길게 누르기: 점 추가
  void _onLongPressStart(LongPressStartDetails details) {
    if (!_canEditPoints) {
      tryShowCanvasHint(
        ref,
        widget.playback.isPlaying.value
            ? EditorNoticeKind.pauseToEditPoints
            : EditorNoticeKind.showLineToEditPoints,
      );
      return;
    }
    final int? pressedPointIndex = _pressedPointIndex;
    if (pressedPointIndex != null) {
      _heldPointIndex = pressedPointIndex;
      _startPointDrag(pressedPointIndex, details.localPosition);
      // X는 손을 떼면 보임 (끌면 선택이 갱신되며 사라짐)
      if (!_isTargetEditing && !_isPressOnLandingKnob) {
        _editorNotifier.showPointRemoveBadge();
      }
      HapticFeedback.selectionClick();
      return;
    }
    final int? pressedFlightIndex = _findFlightIndexAt(details.localPosition);
    if (pressedFlightIndex != null) {
      _editorNotifier.selectFlight(pressedFlightIndex);
      HapticFeedback.selectionClick();
      return;
    }
    final EditorState editorState = ref.read(editorProvider);
    if (CanvasEmptySpaceAction.resolveLongPress(editorState) ==
        CanvasEmptySpaceAction.addPoint) {
      _addPointAt(details.localPosition);
      HapticFeedback.selectionClick();
    }
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_gestureMode != CanvasGestureMode.movePoint) return;
    if (_heldPointIndex != null &&
        details.offsetFromOrigin.distance < _holdJitterPixels) {
      return;
    }
    _heldPointIndex = null;
    _dragPointTo(details.localPosition);
  }

  /// 옮기지 않고 뗌: 탭과 같이 그 점의 시각으로 이동
  void _onLongPressEnd(LongPressEndDetails details) {
    final int? heldPointIndex = _heldPointIndex;
    _heldPointIndex = null;
    if (heldPointIndex == null || _isTargetEditing) return;
    if (heldPointIndex < _points.length) {
      widget.playback.seekTo(_points[heldPointIndex].time);
    }
  }

  void _addPointAt(Offset viewportPosition) => addPointAtCurrentFrame(
    notifier: _editorNotifier,
    normalizedPosition: _viewTransform.toNormalizedPosition(viewportPosition),
    isPlacingPoints: ref.read(impactPickProvider).isPlacingPoints,
    playback: widget.playback,
  );

  BallFlight? get _addingFlight => ref.read(pointAddProvider)
      ? ref.read(editorProvider).selectedFlight
      : null;

  Offset? _addPointFromButton(Offset position, {bool isDragStart = false}) =>
      addPointFromButton(
        notifier: _editorNotifier,
        flight: _addingFlight!,
        viewTransform: _viewTransform,
        viewportPosition: position,
        displayTime: _displayTime,
        playback: widget.playback,
        isDragStart: isDragStart,
        videoAspectRatio: widget.videoAspectRatio,
      );

  /// 점 추가 중 선에 바짝 누른 채 끎: 점을 넣고 바로 그 점을 끔
  void _addPointToDrag() {
    if (_pressedPointIndex != null ||
        !_canEditPoints ||
        _addingFlight == null) {
      return;
    }
    final Offset? shownLinePosition = _addPointFromButton(
      _pressedPosition,
      isDragStart: true,
    );
    if (shownLinePosition == null) return;
    _pressedPointIndex = ref.read(editorProvider).selectedPointIndex;
    _grabOffset = shownLinePosition - _pressedPosition;
    _editorNotifier.joinNextDragToAddedPoint();
  }

  /// 끌기 시작 (손가락 수가 바뀌면 끝 > 시작이 다시 옴)
  void _onScaleStart(ScaleStartDetails details) {
    if (details.pointerCount == 1 && !_hasUsedMultiplePointers) {
      _addPointToDrag();
    }
    final int? pressedPointIndex = _pressedPointIndex;
    _gestureMode = CanvasGestureMode.resolve(
      pointerCount: details.pointerCount,
      hasPressedPoint: pressedPointIndex != null,
      isZoomed: widget.canvasZoom.value.isZoomed,
      hasUsedMultiplePointers: _hasUsedMultiplePointers,
    );
    _previousGestureScale = 1;
    if (_gestureMode == CanvasGestureMode.scrubFrames) _frameScrubber.start();
    if (_gestureMode != CanvasGestureMode.movePoint) return;
    _startPointDrag(pressedPointIndex!, details.localFocalPoint);
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    switch (_gestureMode) {
      case CanvasGestureMode.none:
        return;
      case CanvasGestureMode.scrubFrames:
        _frameScrubber.dragBy(details.focalPointDelta.dx);
      case CanvasGestureMode.movePoint:
        _dragPointTo(details.localFocalPoint);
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
    _finishPointDrag();
    _gestureMode = CanvasGestureMode.none;
    _pressedPointIndex = null;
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
            onLongPressMoveUpdate: _onLongPressMoveUpdate,
            onLongPressEnd: _onLongPressEnd,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
          ),
        );
      },
    );
  }
}
