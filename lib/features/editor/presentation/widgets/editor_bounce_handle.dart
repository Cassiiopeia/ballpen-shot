import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 착지 뒤 튐의 멈춘 자리 손잡이: 끌어 옮김 (#241)
/// 확대·반전 밖(뷰포트 좌표)이라 크기가 일정, 재생 중·선 숨김·다른 점을 끄는 중에는 없음
class EditorBounceHandle extends ConsumerStatefulWidget {
  const EditorBounceHandle({
    super.key,
    required this.playback,
    required this.canvasZoom,
    required this.isPointDragging,
  });

  final EditorPlayback playback;
  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<bool> isPointDragging;

  @override
  ConsumerState<EditorBounceHandle> createState() => _EditorBounceHandleState();
}

class _EditorBounceHandleState extends ConsumerState<EditorBounceHandle> {
  // 잡히는 영역 한 변 (화면 거리)
  static const double _hitExtent = 40;

  // 끄는 중인 손잡이의 뷰포트 위치
  Offset _dragPosition = Offset.zero;

  @override
  Widget build(BuildContext context) {
    final (
      BallFlight? flight,
      bool isMirrored,
      bool isTrajectoryVisible,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.selectedFlight, state.isMirrored, state.isTrajectoryVisible),
      ),
    );
    // PRO 가 아니면 손잡이 없음 (저장돼 있는 튐은 그대로 그림)
    final bool canEditBounce = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllLineStyles,
      ),
    );
    final Offset? restOffset = flight?.bounceRestOffset;
    if (!canEditBounce ||
        flight == null ||
        restOffset == null ||
        !isTrajectoryVisible ||
        flight.bounceSamples.isEmpty) {
      return const SizedBox.shrink();
    }
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            ListenableBuilder(
              listenable: Listenable.merge(<Listenable>[
                widget.playback.position,
                widget.playback.isPlaying,
                widget.canvasZoom,
                widget.isPointDragging,
              ]),
              builder: (BuildContext context, Widget? child) => _buildHandle(
                flight,
                flight.points.last.position + restOffset,
                CanvasViewTransform(
                  viewportSize: constraints.biggest,
                  zoom: widget.canvasZoom.value,
                  isMirrored: isMirrored,
                ),
              ),
            ),
      ),
    );
  }

  Widget _buildHandle(
    BallFlight flight,
    Offset storedRest,
    CanvasViewTransform viewTransform,
  ) {
    if (widget.playback.isPlaying.value || widget.isPointDragging.value) {
      return const SizedBox.shrink();
    }
    final Duration time = widget.playback.position.value;
    final Offset position = viewTransform.toViewportPosition(
      flight.toFramePosition(storedRest, time),
    );
    final EditorNotifier notifier = ref.read(editorProvider.notifier);
    return Stack(
      children: <Widget>[
        Positioned(
          left: position.dx - _hitExtent / 2,
          top: position.dy - _hitExtent / 2,
          width: _hitExtent,
          height: _hitExtent,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (DragStartDetails details) {
              notifier.recordUndoPoint();
              _dragPosition = position;
            },
            onPanUpdate: (DragUpdateDetails details) {
              _dragPosition += details.delta;
              notifier.moveBounceRest(
                flight.toStoredPosition(
                  viewTransform.toNormalizedPosition(_dragPosition),
                  time,
                ),
              );
            },
            child: const CustomPaint(painter: _BounceRestPainter()),
          ),
        ),
      ],
    );
  }
}

/// 멈춘 자리: 흰 점 + 모서리 괄호 (밝은 영상에서도 보이게 어두운 밑선)
class _BounceRestPainter extends CustomPainter {
  const _BounceRestPainter();

  static const double _bracketHalfExtent = 10;
  static const double _bracketLength = 5;
  static const double _dotRadius = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final Path brackets = Path();
    for (final double horizontal in <double>[-1, 1]) {
      for (final double vertical in <double>[-1, 1]) {
        final Offset corner =
            center +
            Offset(
              horizontal * _bracketHalfExtent,
              vertical * _bracketHalfExtent,
            );
        brackets
          ..moveTo(corner.dx - horizontal * _bracketLength, corner.dy)
          ..lineTo(corner.dx, corner.dy)
          ..lineTo(corner.dx, corner.dy - vertical * _bracketLength);
      }
    }
    final Paint stroke = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawPath(
        brackets,
        stroke
          ..strokeWidth = 3.5
          ..color = BsColors.handleOutline,
      )
      ..drawPath(
        brackets,
        stroke
          ..strokeWidth = 1.5
          ..color = BsColors.selectionRing,
      )
      ..drawCircle(
        center,
        _dotRadius + 1,
        Paint()..color = BsColors.handleOutline,
      )
      ..drawCircle(center, _dotRadius, Paint()..color = BsColors.selectionRing);
  }

  @override
  bool shouldRepaint(_BounceRestPainter oldDelegate) => false;
}
