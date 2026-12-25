import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_removal_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 길게 누른 점 위의 삭제(X) 버튼 (#371): 확대·반전 밖에 그려 화면 크기 일정, 눌러야 삭제(되돌리기 알림)
/// 끄는 중·재생 중·선 숨기기 중에는 숨김, 위 자리가 없으면 점 아래
class EditorPointRemoveBadge extends ConsumerWidget {
  const EditorPointRemoveBadge({
    super.key,
    required this.playback,
    required this.canvasZoom,
    required this.isPointDragging,
  });

  final EditorPlayback playback;
  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<bool> isPointDragging;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState editorState = ref.watch(editorProvider);
    final BallFlight? flight = editorState.selectedFlight;
    final int? pointIndex = editorState.selectedPointIndex;
    if (!editorState.isPointRemoveBadgeShown ||
        !editorState.isTrajectoryVisible ||
        flight == null ||
        pointIndex == null ||
        pointIndex >= flight.points.length) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return ListenableBuilder(
          listenable: Listenable.merge(<Listenable>[
            canvasZoom,
            isPointDragging,
            playback.position,
            playback.isPlaying,
          ]),
          builder: (BuildContext context, Widget? child) {
            if (isPointDragging.value || playback.isPlaying.value) {
              return const SizedBox.shrink();
            }
            final Offset center = _toBadgeCenter(
              editorState,
              flight,
              pointIndex,
              constraints.biggest,
            );
            const double half = BsSizes.touchTarget / 2;
            return Stack(
              children: <Widget>[
                Positioned(
                  left: center.dx - half,
                  top: center.dy - half,
                  child: child!,
                ),
              ],
            );
          },
          child: PointerInterceptor(
            intercepting: kIsWeb,
            child: BsIconButton(
              icon: Icons.close_rounded,
              semanticLabel: AppLocalizations.of(context).editorDeleteThisPoint,
              onPressed: () => removePointWithNotice(
                editorNotifier: ref.read(editorProvider.notifier),
                noticeNotifier: ref.read(editorNoticeProvider.notifier),
                editorState: editorState,
                pointIndex: pointIndex,
              ),
            ),
          ),
        );
      },
    );
  }

  /// 점의 화면 자리 > 버튼 중심 (영상 틀 안으로)
  Offset _toBadgeCenter(
    EditorState editorState,
    BallFlight flight,
    int pointIndex,
    Size viewportSize,
  ) {
    final CanvasViewTransform viewTransform = CanvasViewTransform(
      viewportSize: viewportSize,
      zoom: canvasZoom.value,
      isMirrored: editorState.isMirrored,
    );
    final List<TrajectoryPoint> handlePoints = viewTransform.toHandlePoints(
      flight.pointsInFrameAt(playback.position.value),
      landingIndex: flight.landingIndex,
      edgeMarginPixels: BsSizes.handleHitRadius,
    );
    final Offset point = viewTransform.toViewportPosition(
      handlePoints[pointIndex].position,
    );
    const double half = BsSizes.touchTarget / 2;
    final double above = point.dy - BsSizes.pointRemoveBadgeClearance;
    return Offset(
      clampDouble(point.dx, half, viewportSize.width - half),
      above >= half ? above : point.dy + BsSizes.pointRemoveBadgeClearance,
    );
  }
}
