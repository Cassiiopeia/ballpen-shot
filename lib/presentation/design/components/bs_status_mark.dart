import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_opacity.dart';
import '../tokens/bs_spacing.dart';

/// 상태 표시 하나: 도는 호(또는 실제 진행률) > 호가 원으로 닫힘 > 확인 표시
/// 같은 16 칸에 그려 상태가 바뀌어도 글과의 간격이 같음
/// 회전이 주변 화면을 다시 그리지 않게 RepaintBoundary 로 분리
class BsStatusMark extends StatefulWidget {
  const BsStatusMark({super.key, required this.isDone, this.progress});

  final bool isDone;
  // 0..1 실제 진행률, null이면 무한 회전
  final double? progress;

  @override
  State<BsStatusMark> createState() => _BsStatusMarkState();
}

class _BsStatusMarkState extends State<BsStatusMark>
    with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: BsMotion.activityRotation,
  );
  late final AnimationController _completion = AnimationController(
    vsync: this,
    duration: BsMotion.fill,
    // 처음부터 끝난 상태면 닫히는 과정 없이 확인 표시
    value: widget.isDone ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(BsStatusMark oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isDone != widget.isDone ||
        oldWidget.progress != widget.progress) {
      _syncMotion();
    }
  }

  void _syncMotion() {
    final bool isReduced = BsMotion.isReduced(context);
    if (widget.isDone) {
      if (isReduced) {
        _completion.value = 1;
        _spin.stop();
      } else {
        // 닫히는 동안 회전 유지 > 다 닫히면 멈춤
        _completion.forward().then((_) {
          if (mounted) _spin.stop();
        });
      }
      return;
    }
    _completion.value = 0;
    if (isReduced || widget.progress != null) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _completion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: BsSizes.statusMark,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_spin, _completion]),
          builder: (BuildContext context, Widget? child) => CustomPaint(
            painter: _StatusMarkPainter(
              turn: _spin.value,
              completion: _completion.value,
              progress: widget.progress,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusMarkPainter extends CustomPainter {
  const _StatusMarkPainter({
    required this.turn,
    required this.completion,
    required this.progress,
  });

  // 무한 회전 호의 길이 (원의 비율)
  static const double _spinningSweepFraction = 0.7;
  // 전체 완료 시간 중 호가 닫히는 구간
  static const double _closingFraction = 0.55;

  final double turn;
  final double completion;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final double closing = (completion / _closingFraction).clamp(0, 1);
    final double checking =
        ((completion - _closingFraction) / (1 - _closingFraction)).clamp(0, 1);
    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = BsSizes.statusMarkStroke
      ..strokeCap = StrokeCap.round
      ..color = Color.lerp(BsColors.textPrimary, BsColors.accent, closing)!;
    final Rect circle = (Offset.zero & size).deflate(
      BsSizes.statusMarkStroke / 2,
    );
    final double startFraction = progress ?? _spinningSweepFraction;
    final double sweep = startFraction + (1 - startFraction) * closing;
    // 실제 진행률일 때만 남은 부분 원
    if (progress != null && checking < 1) {
      canvas.drawOval(
        circle,
        Paint.from(stroke)
          ..color = stroke.color.withValues(
            alpha: BsOpacity.progressTrack * (1 - checking),
          ),
      );
    }
    // 확인 표시가 그려지는 동안 원은 흐려져 사라짐
    canvas.drawArc(
      circle,
      -math.pi / 2 + turn * 2 * math.pi,
      sweep * 2 * math.pi,
      false,
      Paint.from(stroke)..color = stroke.color.withValues(alpha: 1 - checking),
    );
    if (checking == 0) return;
    final Path check = Path()
      ..moveTo(size.width * 0.14, size.height * 0.52)
      ..lineTo(size.width * 0.40, size.height * 0.76)
      ..lineTo(size.width * 0.88, size.height * 0.28);
    for (final metric in check.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * checking), stroke);
    }
  }

  @override
  bool shouldRepaint(_StatusMarkPainter oldDelegate) =>
      oldDelegate.turn != turn ||
      oldDelegate.completion != completion ||
      oldDelegate.progress != progress;
}
