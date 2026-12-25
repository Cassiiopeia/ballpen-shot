import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 착지 끌기 점선: 착지가 더 못 가 손가락과 고리가 떨어지면 둘을 이음 (#648)
/// 떨어지는 순간 선택 진동 1회, 붙거나 놓으면 사라짐 (동작 줄이기는 바로)
class EditorLandingTether extends ConsumerStatefulWidget {
  const EditorLandingTether({
    super.key,
    required this.dragFocalPoint,
    required this.canvasZoom,
    required this.position,
  });

  // 끄는 손가락이 가리키는 뷰포트 위치 (끌지 않으면 null)
  final ValueListenable<Offset?> dragFocalPoint;
  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<Duration> position;

  @override
  ConsumerState<EditorLandingTether> createState() =>
      _EditorLandingTetherState();
}

class _EditorLandingTetherState extends ConsumerState<EditorLandingTether> {
  // 이보다 가까우면 붙어 있는 것으로 봄 (화면 거리)
  static const double _separationPixels = 8;

  // 마지막으로 그린 고리·손가락 자리 (사라지는 동안 유지)
  ({Offset ring, Offset finger})? _line;
  bool _isSeparated = false;

  /// 착지를 끄는 중이고 고리가 손가락에서 떨어졌으면 두 자리, 아니면 null
  ({Offset ring, Offset finger})? _findSeparatedLine(
    BallFlight? flight,
    bool isMirrored,
    Size viewportSize,
  ) {
    final Offset? finger = widget.dragFocalPoint.value;
    final int? landingIndex = flight?.landingIndex;
    final bool isLandingDrag = ref
        .read(editorProvider.notifier)
        .tailDrag
        .isLandingDrag;
    if (finger == null || landingIndex == null || !isLandingDrag) return null;
    final Offset ring =
        CanvasViewTransform(
          viewportSize: viewportSize,
          zoom: widget.canvasZoom.value,
          isMirrored: isMirrored,
        ).toViewportPosition(
          flight!.pointsInFrameAt(widget.position.value)[landingIndex].position,
        );
    return (finger - ring).distance < _separationPixels
        ? null
        : (ring: ring, finger: finger);
  }

  @override
  Widget build(BuildContext context) {
    final (BallFlight? flight, bool isMirrored) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.selectedFlight, state.isMirrored),
      ),
    );
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) =>
            ValueListenableBuilder<Offset?>(
              valueListenable: widget.dragFocalPoint,
              builder: (BuildContext context, Offset? finger, Widget? child) =>
                  _buildLine(context, flight, isMirrored, constraints.biggest),
            ),
      ),
    );
  }

  Widget _buildLine(
    BuildContext context,
    BallFlight? flight,
    bool isMirrored,
    Size viewportSize,
  ) {
    final ({Offset ring, Offset finger})? separated = _findSeparatedLine(
      flight,
      isMirrored,
      viewportSize,
    );
    if (separated != null) {
      if (!_isSeparated) BsHaptics.selection();
      _line = separated;
    }
    _isSeparated = separated != null;
    final ({Offset ring, Offset finger})? line = _line;
    return AnimatedOpacity(
      opacity: _isSeparated ? 1 : 0,
      duration: BsMotion.resolve(context, BsMotion.fast),
      child: line == null
          ? const SizedBox.expand()
          : CustomPaint(
              size: Size.infinite,
              painter: _LandingTetherPainter(
                ring: line.ring,
                finger: line.finger,
              ),
            ),
    );
  }
}

/// 고리에서 손가락까지 옅은 점선 (밝은 영상에서도 보이게 어두운 밑선)
class _LandingTetherPainter extends CustomPainter {
  const _LandingTetherPainter({required this.ring, required this.finger});

  final Offset ring;
  final Offset finger;

  // 점선 길이·간격, 고리 손잡이를 비워 두는 거리 (화면 거리)
  static const double _dashLength = 4;
  static const double _dashGap = 5;
  static const double _ringClearance = 14;
  static const double _strokeWidth = 2;
  static const double _outlineWidth = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final double length = (finger - ring).distance;
    if (length <= _ringClearance) return;
    final Offset direction = (finger - ring) / length;
    final Paint outline = Paint()
      ..color = BsColors.handleOutline
      ..strokeWidth = _outlineWidth
      ..strokeCap = StrokeCap.round;
    final Paint dash = Paint()
      ..color = BsColors.handleDim
      ..strokeWidth = _strokeWidth
      ..strokeCap = StrokeCap.round;
    for (
      double at = _ringClearance;
      at < length;
      at += _dashLength + _dashGap
    ) {
      final Offset from = ring + direction * at;
      final Offset to = ring + direction * math.min(at + _dashLength, length);
      canvas.drawLine(from, to, outline);
      canvas.drawLine(from, to, dash);
    }
  }

  @override
  bool shouldRepaint(_LandingTetherPainter oldDelegate) =>
      oldDelegate.ring != ring || oldDelegate.finger != finger;
}
