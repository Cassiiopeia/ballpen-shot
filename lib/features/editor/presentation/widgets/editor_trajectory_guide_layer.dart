import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_guide_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 편집 안내선 층: 찍은 점들이 이어지는 곡선 전체 표시 (스타일 궤적 아래)
/// 카메라 움직임이 있는 타구는 지금 재생 시각 프레임의 화면 좌표에 표시 (#135)
class EditorTrajectoryGuideLayer extends ConsumerStatefulWidget {
  const EditorTrajectoryGuideLayer({
    super.key,
    required this.canvasZoom,
    required this.position,
  });

  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<Duration> position;

  @override
  ConsumerState<EditorTrajectoryGuideLayer> createState() =>
      _EditorTrajectoryGuideLayerState();
}

class _EditorTrajectoryGuideLayerState
    extends ConsumerState<EditorTrajectoryGuideLayer> {
  final TrajectoryGuidePathCache _pathCache = TrajectoryGuidePathCache();

  @override
  Widget build(BuildContext context) {
    final BallFlight? flight = ref.watch(
      editorProvider.select((EditorState state) => state.selectedFlight),
    );
    if (flight?.cameraMotion == null) {
      return _buildGuide(flight?.curve.samples ?? const <Offset>[]);
    }
    return ValueListenableBuilder<Duration>(
      valueListenable: widget.position,
      builder: (BuildContext context, Duration time, Widget? child) =>
          _buildGuide(flight!.curveSamplesInFrameAt(time)),
    );
  }

  /// 화면 좌표 표본 > 안내선
  Widget _buildGuide(List<Offset> samples) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: EditorTrajectoryGuidePainter(
          samples: samples,
          pathCache: _pathCache,
          canvasZoom: widget.canvasZoom,
        ),
      ),
    );
  }
}
