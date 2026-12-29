import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_shot_lines.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 한 선이 두께 > 꼬리 > 효과 > 착지·정점을 바꿔 가며 날아감 (동작 줄이기: 세 선 정지)
class ProEffectPreview extends StatefulWidget {
  const ProEffectPreview({super.key});

  @override
  State<ProEffectPreview> createState() => _ProEffectPreviewState();
}

class _ProEffectPreviewState extends State<ProEffectPreview>
    with SingleTickerProviderStateMixin {
  static const Duration _stepDuration = Duration(milliseconds: 1800);
  // 단계 수: 두께, 꼬리, 효과, 착지·정점
  static const int _stepCount = 4;
  // 한 단계에서 선이 날아가는 구간 (단계 시간 비율), 그 뒤는 착지 효과·머무름
  static const double _flightPortion = 0.66;
  // 착지 효과가 펼쳐지는 시간 (선 끝 뒤)
  static const Duration _landingSpan = Duration(milliseconds: 600);

  late final AnimationController _cycle = AnimationController(
    vsync: this,
    duration: _stepDuration * _stepCount,
  )..addListener(_syncStep);
  // 지금 단계: 바뀔 때만 칩 줄을 다시 만듦
  final ValueNotifier<int> _step = ValueNotifier<int>(0);

  void _syncStep() =>
      _step.value = (_cycle.value * _stepCount).floor() % _stepCount;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _cycle.stop();
    } else if (!_cycle.isAnimating) {
      _cycle.repeat();
    }
  }

  @override
  void dispose() {
    _cycle.dispose();
    _step.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isReduced = BsMotion.isReduced(context);
    final AppLocalizations texts = AppLocalizations.of(context);
    final List<String> chipLabels = <String>[
      texts.proChipWidth,
      texts.proChipTail,
      texts.proChipEffect,
      texts.proChipLandingApex,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(BsRadius.sm),
            child: ColoredBox(
              color: BsColors.background,
              child: SizedBox(
                width: double.infinity,
                height: BsSizes.proEffectHeight,
                // 매 프레임은 선 그림만 다시 그림
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _EffectPainter(cycle: _cycle, isStill: isReduced),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.md),
        ValueListenableBuilder<int>(
          valueListenable: _step,
          builder: (BuildContext context, int step, Widget? child) => Wrap(
            spacing: BsSpacing.xs,
            runSpacing: BsSpacing.xs,
            children: <Widget>[
              for (final (int index, String label) in chipLabels.indexed)
                _StepChip(label: label, isCurrent: !isReduced && index == step),
            ],
          ),
        ),
      ],
    );
  }
}

class _EffectPainter extends CustomPainter {
  _EffectPainter({required this.cycle, required this.isStill})
    : super(repaint: cycle);

  final Animation<double> cycle;
  // 동작 줄이기 정지 그림
  final bool isStill;

  @override
  void paint(Canvas canvas, Size size) {
    ProLine line(
      TrajectoryStyle style, {
      required double endX,
      required double apex,
    }) => (
      curve: proArcCurve(
        size,
        start: Offset(size.width * 0.07, size.height * 0.88),
        end: Offset(size.width * endX, size.height * 0.8),
        apexY: size.height * apex,
      ),
      style: style,
    );
    final double steps = cycle.value * _ProEffectPreviewState._stepCount;
    final int? step = isStill
        ? null
        : steps.floor() % _ProEffectPreviewState._stepCount;
    // 1 넘으면 선이 다 그려진 뒤
    final double flight =
        (steps - steps.floor()) / _ProEffectPreviewState._flightPortion;
    final double progress = Curves.easeOut.transform(flight.clamp(0.0, 1.0));
    switch (step) {
      case null:
        for (final ProLine still in <ProLine>[
          line(_thick, endX: 0.66, apex: 0.45),
          line(proSceneStyle('meteor'), endX: 0.8, apex: 0.28),
          line(proSceneStyle('gold_line'), endX: 0.92, apex: 0.12),
        ]) {
          proLinePainter(still).paint(canvas, size);
        }
      case 0:
        _paintFlying(
          canvas,
          size,
          line(_thick, endX: 0.88, apex: 0.2),
          progress,
        );
      case 1:
        _paintFlying(
          canvas,
          size,
          line(proSceneStyle('meteor'), endX: 0.88, apex: 0.2),
          progress * 0.92,
        );
      case 2:
        _paintFlying(
          canvas,
          size,
          line(proSceneStyle('spark'), endX: 0.88, apex: 0.2),
          progress * 0.92,
        );
      default:
        final ProLine landing = line(
          proSceneStyle(
            'gold_line',
          ).copyWith(landingEffect: TrajectoryLandingEffect.ripple),
          endX: 0.88,
          apex: 0.2,
        );
        final Duration position = flight <= 1
            ? landing.curve.endTime * progress
            : landing.curve.endTime +
                  _ProEffectPreviewState._landingSpan * (flight - 1) * 2;
        TrajectoryPainter(
          curve: landing.curve,
          style: landing.style,
          readPosition: () => position,
          isFullPathVisible: false,
          repaint: const AlwaysStoppedAnimation<double>(0),
        ).paint(canvas, size);
    }
  }

  static TrajectoryStyle get _thick => trajectoryPresets.first.style.copyWith(
    thickness: TrajectoryStyle.maximumThickness,
  );

  void _paintFlying(Canvas canvas, Size size, ProLine line, double progress) {
    proLinePainter(line, progress: progress).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_EffectPainter oldDelegate) =>
      oldDelegate.cycle != cycle || oldDelegate.isStill != isStill;
}

class _StepChip extends StatelessWidget {
  const _StepChip({required this.label, required this.isCurrent});

  final String label;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: BsMotion.resolve(context, BsMotion.fast),
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.md,
        vertical: BsSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isCurrent ? BsColors.accent : BsColors.raised,
        borderRadius: BorderRadius.circular(BsRadius.pill),
      ),
      child: Text(
        label,
        style: BsTypography.caption.copyWith(
          color: isCurrent ? BsColors.onAccent : BsColors.textSecondary,
        ),
      ),
    );
  }
}
