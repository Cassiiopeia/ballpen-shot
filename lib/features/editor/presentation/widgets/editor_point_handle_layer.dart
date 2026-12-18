import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_target_editing.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 점 손잡이 층: 선택한 타구의 점 손잡이 표시 (선택 없으면 없음), 끄는 동안은 끄는 점만
/// 터치는 EditorCanvasGestureLayer가 받음. 확대해도 화면상 크기 일정
/// 카메라 움직임이 있는 타구는 지금 재생 시각 프레임의 화면 좌표에 표시 (#135)
/// 선 끝 점은 착지 손잡이 (외삽 꼬리는 착지 손잡이만), 타구마다 처음 보일 때 맥동 2회 (옮긴 착지·동작 줄이기는 생략, #249, #312)
class EditorPointHandleLayer extends ConsumerStatefulWidget {
  const EditorPointHandleLayer({
    super.key,
    required this.canvasZoom,
    required this.isPointDragging,
    required this.position,
  });

  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<bool> isPointDragging;
  final ValueListenable<Duration> position;

  @override
  ConsumerState<EditorPointHandleLayer> createState() =>
      _EditorPointHandleLayerState();
}

class _EditorPointHandleLayerState extends ConsumerState<EditorPointHandleLayer>
    with TickerProviderStateMixin {
  // 착지 손잡이 맥동 횟수
  static const int _landingHintPulseCount = 2;

  late final AnimationController _dragEmphasisController = AnimationController(
    vsync: this,
    duration: BsMotion.fast,
  );
  late final Animation<double> _dragEmphasis = CurvedAnimation(
    parent: _dragEmphasisController,
    curve: BsMotion.curve,
  );
  late final AnimationController _landingHintController = AnimationController(
    vsync: this,
    duration: BsMotion.flightReveal,
  );
  // 착지 맥동을 이미 보여 준 타구 (임팩트 시각 기준)
  final Set<Duration?> _landingHintShownImpactTimes = <Duration?>{};

  @override
  void initState() {
    super.initState();
    widget.isPointDragging.addListener(_onPointDraggingChanged);
  }

  @override
  void didUpdateWidget(EditorPointHandleLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.isPointDragging, widget.isPointDragging)) return;
    oldWidget.isPointDragging.removeListener(_onPointDraggingChanged);
    widget.isPointDragging.addListener(_onPointDraggingChanged);
  }

  @override
  void dispose() {
    widget.isPointDragging.removeListener(_onPointDraggingChanged);
    _dragEmphasisController.dispose();
    _landingHintController.dispose();
    super.dispose();
  }

  void _onPointDraggingChanged() {
    if (BsMotion.isReduced(context)) {
      _dragEmphasisController.value = widget.isPointDragging.value ? 1 : 0;
      return;
    }
    if (widget.isPointDragging.value) {
      _dragEmphasisController.forward();
    } else {
      _dragEmphasisController.reverse();
    }
  }

  /// 옮기지 않은 착지가 처음 보이면 맥동 (타구마다 한 번)
  void _startLandingHintIfFirstShown(BallFlight? flight) {
    if (flight?.landingIndex == null ||
        flight!.isLandingMoved ||
        BsMotion.isReduced(context) ||
        !_landingHintShownImpactTimes.add(flight.impactTime)) {
      return;
    }
    _landingHintController.repeat(count: _landingHintPulseCount);
  }

  @override
  Widget build(BuildContext context) {
    final bool isTargetEditing = ref.watch(
      editorProvider.select(EditorTargetEditing.isActive),
    );
    // 기록 탭 타깃 편집: 점 손잡이 대신 타깃 자리에 착지 손잡이 모양 하나
    if (isTargetEditing) return _buildTargetHandle();
    final (
      BallFlight? flight,
      int? selectedPointIndex,
      bool isMirrored,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.selectedFlight, state.selectedPointIndex, state.isMirrored),
      ),
    );
    _startLandingHintIfFirstShown(flight);
    if (flight?.cameraMotion == null) {
      return _buildHandles(
        flight,
        flight?.points ?? const <TrajectoryPoint>[],
        selectedPointIndex,
        isMirrored,
      );
    }
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.position,
      builder: (BuildContext context, Duration time, Widget? child) =>
          _buildHandles(
            flight,
            flight!.pointsInFrameAt(time),
            selectedPointIndex,
            isMirrored,
          ),
    );
  }

  /// 타깃 손잡이: 재생 시각마다 타깃 자리(카메라 움직임 반영), 표식이 숨은 시각이면 없음
  Widget _buildTargetHandle() {
    final EditorState editorState = ref.watch(editorProvider);
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.position,
      builder: (BuildContext context, Duration time, Widget? child) {
        final List<TrajectoryPoint> handlePoints =
            EditorTargetEditing.handlePointsAt(editorState, time);
        return RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: EditorPointHandlePainter(
              points: handlePoints,
              selectedPointIndex: null,
              isPointDragging: widget.isPointDragging,
              dragEmphasis: _dragEmphasis,
              canvasZoom: widget.canvasZoom,
              landingHintPulse: _landingHintController,
              isMirrored: editorState.isMirrored,
              landingPointIndex: handlePoints.isEmpty ? null : 0,
            ),
          ),
        );
      },
    );
  }

  Widget _buildHandles(
    BallFlight? flight,
    List<TrajectoryPoint> points,
    int? selectedPointIndex,
    bool isMirrored,
  ) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: EditorPointHandlePainter(
          points: points,
          selectedPointIndex: selectedPointIndex,
          isPointDragging: widget.isPointDragging,
          dragEmphasis: _dragEmphasis,
          canvasZoom: widget.canvasZoom,
          landingHintPulse: _landingHintController,
          isMirrored: isMirrored,
          landingPointIndex: flight?.landingIndex,
          hasHandle: flight?.hasPointHandle,
        ),
      ),
    );
  }
}
