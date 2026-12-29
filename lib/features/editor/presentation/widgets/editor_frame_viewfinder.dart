import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/shot_frame.dart';
import 'package:ballpen_shot/presentation/design/components/bs_drag_area.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 저장에 남는 영역 표시: 바깥은 어둡게, 모서리 꺾쇠, 선이 잘리면 알림
/// 옮길 수 있는 쪽 테두리를 끌어 옮김 (그 밖의 터치는 아래 점 편집 층으로 그대로 전달)
/// 비율을 고른 직후 창이 한 번 흔들려 끌 수 있음을 알림, 안내선은 끄는 동안만
class EditorFrameViewfinder extends ConsumerStatefulWidget {
  const EditorFrameViewfinder({super.key, required this.canvasZoom});

  final ValueNotifier<CanvasZoom> canvasZoom;

  @override
  ConsumerState<EditorFrameViewfinder> createState() =>
      _EditorFrameViewfinderState();
}

class _EditorFrameViewfinderState extends ConsumerState<EditorFrameViewfinder>
    with SingleTickerProviderStateMixin {
  // 흔들림이 가장 멀리 가는 거리 (논리 픽셀)
  static const double _nudgeDistance = 10;

  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: BsMotion.slow * 2,
  );
  bool _isDragging = false;

  @override
  void dispose() {
    _nudge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ShotAspectRatio>(
      editorProvider.select((EditorState state) => state.clipEdit.aspectRatio),
      (_, ShotAspectRatio aspectRatio) {
        if (aspectRatio != ShotAspectRatio.original &&
            !BsMotion.isReduced(context)) {
          _nudge.forward(from: 0);
        }
      },
    );
    final EditorState state = ref.watch(editorProvider);
    if (state.clipEdit.aspectRatio == ShotAspectRatio.original) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        final ShotFrameArea frame = state.frameFor(size.aspectRatio);
        // 영상 폭을 다 쓰면 위아래로, 아니면 좌우로 옮김
        final bool isMovedVertically = frame.area.width >= 1;
        return ValueListenableBuilder<CanvasZoom>(
          valueListenable: widget.canvasZoom,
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
                    child: AnimatedBuilder(
                      animation: _nudge,
                      builder: (BuildContext context, _) {
                        // 한 번 갔다가 제자리
                        final double shift =
                            math.sin(_nudge.value * math.pi * 2) *
                            _nudgeDistance;
                        return CustomPaint(
                          painter: _ViewfinderPainter(
                            area.shift(
                              isMovedVertically
                                  ? Offset(0, shift)
                                  : Offset(shift, 0),
                            ),
                            hasGuides: _isDragging,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                for (final Rect edge in _toDragEdges(area, isMovedVertically))
                  Positioned.fromRect(
                    rect: edge,
                    child: _buildDragArea(size, zoom),
                  ),
                // 끌기 영역 뒤에 둠: 끄는 중에 나타나도 끌기 영역의 자리가 바뀌지 않게
                if (frame.isLineCut) _buildCutNotice(context, area, size),
              ],
            );
          },
        );
      },
    );
  }

  /// 옮기는 방향의 두 테두리에 걸친 누름 띠 (두께 44)
  List<Rect> _toDragEdges(Rect area, bool isMovedVertically) {
    const double thickness = BsSizes.touchTarget;
    return <Rect>[
      if (isMovedVertically) ...<Rect>[
        Rect.fromLTWH(
          area.left,
          area.top - thickness / 2,
          area.width,
          thickness,
        ),
        Rect.fromLTWH(
          area.left,
          area.bottom - thickness / 2,
          area.width,
          thickness,
        ),
      ] else ...<Rect>[
        Rect.fromLTWH(
          area.left - thickness / 2,
          area.top,
          thickness,
          area.height,
        ),
        Rect.fromLTWH(
          area.right - thickness / 2,
          area.top,
          thickness,
          area.height,
        ),
      ],
    ];
  }

  /// 끌기 1회가 되돌리기 1회
  Widget _buildDragArea(Size size, CanvasZoom zoom) {
    final EditorNotifier notifier = ref.read(editorProvider.notifier);
    return BsDragArea(
      semanticLabel: AppLocalizations.of(context).editorFrameMove,
      onDragStarted: () {
        notifier.recordUndoPoint();
        setState(() => _isDragging = true);
      },
      onDragged: (Offset delta) => notifier.dragFrame(
        Offset(
          delta.dx / (size.width * zoom.scale),
          delta.dy / (size.height * zoom.scale),
        ),
        videoAspectRatio: size.aspectRatio,
      ),
      onDragEnded: () {
        if (mounted) setState(() => _isDragging = false);
      },
    );
  }

  Widget _buildCutNotice(BuildContext context, Rect area, Size size) {
    return Positioned(
      left: 0,
      right: 0,
      // 영상 아래 버튼 줄(소리·비율)을 가리지 않는 높이부터
      bottom: math.max(
        (size.height - area.bottom).clamp(0, size.height) + BsSpacing.sm,
        BsSizes.touchTarget + BsSpacing.lg,
      ),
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
}

class _ViewfinderPainter extends CustomPainter {
  const _ViewfinderPainter(this.area, {required this.hasGuides});

  // 모서리 꺾쇠 길이 (논리 픽셀)
  static const double _bracketLength = 20;

  final Rect area;
  // 끄는 동안의 3등분 안내선
  final bool hasGuides;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawDRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.zero),
      RRect.fromRectAndRadius(area, Radius.zero),
      Paint()..color = BsColors.scrim,
    );
    if (hasGuides) {
      final Paint guide = Paint()
        ..color = BsColors.line
        ..strokeWidth = BsSizes.borderWidth;
      for (int third = 1; third < 3; third++) {
        final double x = area.left + area.width * third / 3;
        final double y = area.top + area.height * third / 3;
        canvas
          ..drawLine(Offset(x, area.top), Offset(x, area.bottom), guide)
          ..drawLine(Offset(area.left, y), Offset(area.right, y), guide);
      }
    }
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
      oldDelegate.area != area || oldDelegate.hasGuides != hasGuides;
}
