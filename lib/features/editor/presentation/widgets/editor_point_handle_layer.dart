import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 점 손잡이 층: 선택한 타구의 점마다 고리 손잡이 표시 (선택 없으면 없음), 드래그 중 확대 링
/// 터치는 EditorCanvasGestureLayer가 받음. 확대해도 화면상 크기 일정
/// 카메라 움직임이 있는 타구는 지금 재생 시각 프레임의 화면 좌표에 표시 (#135)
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
    with SingleTickerProviderStateMixin {
  late final AnimationController _dragEmphasisController = AnimationController(
    vsync: this,
    duration: BsMotion.fast,
  );
  late final Animation<double> _dragEmphasis = CurvedAnimation(
    parent: _dragEmphasisController,
    curve: BsMotion.curve,
  );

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
    super.dispose();
  }

  void _onPointDraggingChanged() {
    if (widget.isPointDragging.value) {
      _dragEmphasisController.forward();
    } else {
      _dragEmphasisController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final (BallFlight? flight, int? selectedPointIndex) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.selectedFlight, state.selectedPointIndex),
      ),
    );
    if (flight?.cameraMotion == null) {
      return _buildHandles(
        flight?.points ?? const <TrajectoryPoint>[],
        selectedPointIndex,
      );
    }
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.position,
      builder: (BuildContext context, Duration time, Widget? child) =>
          _buildHandles(flight!.pointsInFrameAt(time), selectedPointIndex),
    );
  }

  Widget _buildHandles(List<TrajectoryPoint> points, int? selectedPointIndex) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: EditorPointHandlePainter(
          points: points,
          selectedPointIndex: selectedPointIndex,
          dragEmphasis: _dragEmphasis,
          canvasZoom: widget.canvasZoom,
        ),
      ),
    );
  }
}
