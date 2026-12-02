import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_trace.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';

/// 디버그 모드 추적 표시: 추적 점(채운 점), 예측 창(원), 놓친 프레임(X)
/// 영상과 함께 확대·반전되는 층에 둠, 터치는 받지 않음
class EditorDebugTrackOverlay extends ConsumerWidget {
  const EditorDebugTrackOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<FlightTrace> traces = ref.watch(
      autoTrackProvider.select((AutoTrackState state) => state.flightTraces),
    );
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _DebugTrackPainter(traces),
      ),
    );
  }
}

class _DebugTrackPainter extends CustomPainter {
  const _DebugTrackPainter(this.traces);

  // 점 반지름, 놓친 표시 반길이, 선 굵기 (논리 픽셀)
  static const double _pointRadius = 2;
  static const double _missedHalfLength = 3;
  static const double _strokeWidth = 1;

  final List<FlightTrace> traces;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint pointPaint = Paint()..color = BsColors.accent;
    final Paint windowPaint = Paint()
      ..color = BsColors.guideLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    final Paint missedPaint = Paint()
      ..color = BsColors.danger
      ..strokeWidth = _strokeWidth;
    for (final FlightTrace trace in traces) {
      for (final TrackedFrame frame in trace.frames) {
        if (frame.windowRadiusWidthFraction > 0) {
          canvas.drawCircle(
            Offset(
              frame.predictedX * size.width,
              frame.predictedY * size.height,
            ),
            frame.windowRadiusWidthFraction * size.width,
            windowPaint,
          );
        }
        final Offset center = Offset(
          frame.position.x * size.width,
          frame.position.y * size.height,
        );
        if (frame.isFound) {
          canvas.drawCircle(center, _pointRadius, pointPaint);
        } else {
          _drawCross(canvas, center, missedPaint);
        }
      }
    }
  }

  void _drawCross(Canvas canvas, Offset center, Paint paint) {
    const Offset diagonal = Offset(_missedHalfLength, _missedHalfLength);
    const Offset antiDiagonal = Offset(_missedHalfLength, -_missedHalfLength);
    canvas
      ..drawLine(center - diagonal, center + diagonal, paint)
      ..drawLine(center - antiDiagonal, center + antiDiagonal, paint);
  }

  @override
  bool shouldRepaint(_DebugTrackPainter oldDelegate) =>
      !identical(oldDelegate.traces, traces);
}
