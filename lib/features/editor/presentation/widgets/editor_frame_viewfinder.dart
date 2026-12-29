import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/shot_frame.dart';
import 'package:ballpen_shot/presentation/design/components/bs_drag_grip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 저장에 남는 영역 표시: 바깥은 어둡게, 모서리 꺾쇠, 선이 잘리면 알림
/// 왼쪽 변 손잡이를 끌어 옮김 (영역 밖 터치는 아래 점 편집 층으로 그대로 전달)
class EditorFrameViewfinder extends ConsumerWidget {
  const EditorFrameViewfinder({super.key, required this.canvasZoom});

  final ValueNotifier<CanvasZoom> canvasZoom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EditorState state = ref.watch(editorProvider);
    if (state.clipEdit.aspectRatio == ShotAspectRatio.original) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        final ShotFrameArea frame = state.frameFor(size.aspectRatio);
        return ValueListenableBuilder<CanvasZoom>(
          valueListenable: canvasZoom,
          builder: (BuildContext context, CanvasZoom zoom, _) {
            final Rect area = Rect.fromLTWH(
              zoom.translation.dx + frame.area.left * size.width * zoom.scale,
              zoom.translation.dy + frame.area.top * size.height * zoom.scale,
              frame.area.width * size.width * zoom.scale,
              frame.area.height * size.height * zoom.scale,
            );
            return Stack(
              children: <Widget>[
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _ViewfinderPainter(area)),
                  ),
                ),
                if (frame.isLineCut) _buildCutNotice(context, area, size),
                _buildMoveHandle(context, ref, area, size, zoom, frame.area),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildCutNotice(BuildContext context, Rect area, Size size) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: (size.height - area.bottom).clamp(0, size.height) + BsSpacing.sm,
      child: IgnorePointer(
        child: Center(
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              color: BsColors.videoOverlayFill,
              shape: StadiumBorder(),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: BsSpacing.md,
                vertical: BsSpacing.xs,
              ),
              child: Text(
                AppLocalizations.of(context).editorFrameLineCut,
                style: BsTypography.caption,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 영역 왼쪽 변 가운데 손잡이 (누르는 곳 48): 끌기 1회가 되돌리기 1회
  Widget _buildMoveHandle(
    BuildContext context,
    WidgetRef ref,
    Rect area,
    Size size,
    CanvasZoom zoom,
    Rect frameArea,
  ) {
    final EditorNotifier notifier = ref.read(editorProvider.notifier);
    return Positioned(
      left: area.left.clamp(0, size.width - BsSizes.touchTarget),
      top: (area.center.dy - BsSizes.touchTarget / 2).clamp(
        0,
        size.height - BsSizes.touchTarget,
      ),
      child: BsDragGrip(
        icon: Icons.open_with_rounded,
        semanticLabel: AppLocalizations.of(context).editorFrameMove,
        onDragStarted: notifier.recordUndoPoint,
        onDragged: (Offset delta) => notifier.dragFrame(
          Offset(
            delta.dx / (size.width * zoom.scale),
            delta.dy / (size.height * zoom.scale),
          ),
          videoAspectRatio: size.aspectRatio,
        ),
      ),
    );
  }
}

class _ViewfinderPainter extends CustomPainter {
  const _ViewfinderPainter(this.area);

  // 모서리 꺾쇠 길이 (논리 픽셀)
  static const double _bracketLength = 20;

  final Rect area;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawDRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.zero),
      RRect.fromRectAndRadius(area, Radius.zero),
      Paint()..color = BsColors.scrim,
    );
    final Paint bracket = Paint()
      ..color = BsColors.accent
      ..strokeWidth = BsSizes.selectionMarkStrokeWidth
      ..style = PaintingStyle.stroke;
    for (final (Offset corner, double toRight, double toBottom)
        in <(Offset, double, double)>[
          (area.topLeft, 1, 1),
          (area.topRight, -1, 1),
          (area.bottomLeft, 1, -1),
          (area.bottomRight, -1, -1),
        ]) {
      canvas.drawPath(
        Path()
          ..moveTo(corner.dx, corner.dy + toBottom * _bracketLength)
          ..lineTo(corner.dx, corner.dy)
          ..lineTo(corner.dx + toRight * _bracketLength, corner.dy),
        bracket,
      );
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter oldDelegate) =>
      oldDelegate.area != area;
}
