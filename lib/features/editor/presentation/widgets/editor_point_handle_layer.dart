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

/// 점 손잡이 층: 선택한 타구의 점마다 고리 손잡이 표시 (선택 없으면 없음), 드래그 중 확대 링
/// 터치는 EditorCanvasGestureLayer가 받음. 확대해도 화면상 크기 일정
/// 카메라 움직임이 있는 타구는 지금 재생 시각 프레임의 화면 좌표에 표시 (#135)
/// 선 끝 점은 착지 손잡이 (외삽 꼬리는 착지 손잡이만), 타구마다 처음 보일 때 맥동 2회 (옮긴 착지·동작 줄이기는 생략, #249, #312)
/// 기록 탭에서 타깃이 보이면 점 손잡이 대신 타깃 자리에 착지 손잡이 모양 하나 (EditorTargetEditing)
class EditorPointHandleLayer extends ConsumerStatefulWidget {
  const EditorPointHandleLayer({
    super.key,
    required this.canvasZoom,
    required this.isPointDragging,
    required this.position,
    required this.bottomPanelTop,
  });

  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<bool> isPointDragging;
  final ValueListenable<Duration> position;
  // 아래 유리 판 위 가장자리 y (뷰포트 기준, 착지 손잡이를 판 위로 당김)
  final ValueListenable<double> bottomPanelTop;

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
              dragEmphasis: _dragEmphasis,
              canvasZoom: widget.canvasZoom,
              landingHintPulse: _landingHintController,
              bottomPanelTop: widget.bottomPanelTop,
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
          dragEmphasis: _dragEmphasis,
          canvasZoom: widget.canvasZoom,
          landingHintPulse: _landingHintController,
          bottomPanelTop: widget.bottomPanelTop,
          isMirrored: isMirrored,
          landingPointIndex: flight?.landingIndex,
          hasHandle: flight?.hasPointHandle,
        ),
      ),
    );
  }
}
