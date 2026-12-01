import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_guide_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';

/// 편집 안내선 층: 찍은 점들이 이어지는 곡선 전체 표시 (스타일 궤적 아래)
class EditorTrajectoryGuideLayer extends ConsumerStatefulWidget {
  const EditorTrajectoryGuideLayer({super.key, required this.canvasZoom});

  final ValueListenable<CanvasZoom> canvasZoom;

  @override
  ConsumerState<EditorTrajectoryGuideLayer> createState() =>
      _EditorTrajectoryGuideLayerState();
}

class _EditorTrajectoryGuideLayerState
    extends ConsumerState<EditorTrajectoryGuideLayer> {
  final TrajectoryGuidePathCache _pathCache = TrajectoryGuidePathCache();

  @override
  Widget build(BuildContext context) {
    final TrajectoryCurve curve = ref.watch(
      editorProvider.select((EditorState state) => state.curve),
    );
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: EditorTrajectoryGuidePainter(
          curve: curve,
          pathCache: _pathCache,
          canvasZoom: widget.canvasZoom,
        ),
      ),
    );
  }
}
