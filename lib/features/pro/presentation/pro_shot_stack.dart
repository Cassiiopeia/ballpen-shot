import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_shot_lines.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/presentation/design/components/bs_course_backdrop.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 첫 장면: 캐릭터가 칠 때마다 다른 PRO 선이 하늘에 쌓임 (동작 줄이기: 쌓인 정지 그림)
class ProShotStack extends StatefulWidget {
  const ProShotStack({super.key});

  @override
  State<ProShotStack> createState() => _ProShotStackState();
}

class _ProShotStackState extends State<ProShotStack>
    with SingleTickerProviderStateMixin {
  // 한 번 치는 주기, 휘두름·비행이 차지하는 구간 (주기 비율)
  static const Duration _shotPeriod = Duration(milliseconds: 1500);
  static const double _swingEnd = 0.28;
  static const double _flightStart = 0.1;
  static const double _flightLength = 0.62;
  // 하늘에 남는 선 수, 가장 오래된 선으로 갈수록 옅어지는 폭
  static const int _keptShotCount = 6;
  static const double _ageFade = 0.09;
  // 차례로 보여 주는 프리셋
  static const List<String> _presetIds = <String>[
    'tour', 'neon', 'sunset', 'comet', 'meteor', 'gold_line', //
    'aurora', 'laser', 'spark', 'broadcast_duo', 'highlighter', 'dot',
  ];
  // 타구마다 (착지 x, 착지 y, 정점 높이)
  static const List<(double, double, double)> _shots =
      <(double, double, double)>[
        (0.95, 0.70, 0.12),
        (0.80, 0.73, 0.26),
        (0.98, 0.66, 0.34),
        (0.89, 0.71, 0.18),
        (0.72, 0.76, 0.42),
        (0.93, 0.64, 0.50),
        (0.86, 0.70, 0.10),
        (0.78, 0.68, 0.22),
        (0.97, 0.72, 0.40),
      ];

  late final AnimationController _shot = AnimationController(
    vsync: this,
    duration: _shotPeriod,
  )..addListener(_countShots);
  // 지금 날아가는 타구 번호 (그 앞의 것들이 쌓인 선)
  int _flyingIndex = _keptShotCount;
  double _lastValue = 0;
  ui.Image? _stackedImage;
  (Size, int)? _stackedKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _shot.stop();
    } else if (!_shot.isAnimating) {
      _shot.repeat();
    }
  }

  @override
  void dispose() {
    _shot.dispose();
    _stackedImage?.dispose();
    super.dispose();
  }

  void _countShots() {
    if (_shot.value < _lastValue) setState(() => _flyingIndex++);
    _lastValue = _shot.value;
  }

  String _presetIdAt(int index) => _presetIds[index % _presetIds.length];

  ProLine _lineAt(Size box, int index) {
    final (double x, double y, double apex) = _shots[index % _shots.length];
    return (
      curve: proCourseShot(box, landingX: x, landingY: y, apexHeight: apex),
      style: proSceneStyle(_presetIdAt(index)),
    );
  }

  /// 쌓인 선 그림: 타구가 넘어갈 때만 다시 구움
  ui.Image _resolveStacked(Size box, double pixelRatio, int lastIndex) {
    final (Size, int) key = (box, lastIndex);
    final ui.Image? cached = _stackedImage;
    if (cached != null && key == _stackedKey) return cached;
    cached?.dispose();
    final int firstIndex = lastIndex - _keptShotCount + 1;
    _stackedKey = key;
    return _stackedImage = bakeProLines(
      box,
      pixelRatio,
      <ProLine>[
        for (int index = firstIndex; index <= lastIndex; index++)
          _lineAt(box, index),
      ],
      opacities: <double>[
        for (int index = firstIndex; index <= lastIndex; index++)
          1 - (lastIndex - index) * _ageFade,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isReduced = BsMotion.isReduced(context);
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    // 동작 줄이기: 날아가는 선 없이 지금 타구까지 쌓인 그림
    final int lastStacked = isReduced ? _flyingIndex : _flyingIndex - 1;
    final TrajectoryPreset shown = trajectoryPresets.firstWhere(
      (TrajectoryPreset preset) => preset.id == _presetIdAt(_flyingIndex),
    );
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Size box = constraints.biggest;
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              RepaintBoundary(
                child: BsCourseBackdrop(
                  swing: isReduced
                      ? null
                      : _shot.drive(
                          CurveTween(curve: const Interval(0, _swingEnd)),
                        ),
                ),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: _StackPainter(
                    stacked: _resolveStacked(box, pixelRatio, lastStacked),
                    flying: isReduced ? null : _lineAt(box, _flyingIndex),
                    shot: _shot,
                  ),
                ),
              ),
              Positioned(
                left: BsSpacing.lg,
                top: BsSpacing.xl,
                child: _NameChip(preset: shown),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StackPainter extends CustomPainter {
  _StackPainter({
    required this.stacked,
    required this.flying,
    required this.shot,
  }) : super(repaint: shot);

  final ui.Image stacked;
  final ProLine? flying;
  final Animation<double> shot;

  @override
  void paint(Canvas canvas, Size size) {
    drawBakedProLines(canvas, size, stacked);
    final ProLine? line = flying;
    if (line == null) return;
    final double progress = Curves.easeOut.transform(
      ((shot.value - _ProShotStackState._flightStart) /
              _ProShotStackState._flightLength)
          .clamp(0.0, 1.0),
    );
    if (progress > 0) {
      proLinePainter(line, progress: progress).paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(_StackPainter oldDelegate) =>
      oldDelegate.stacked != stacked || oldDelegate.flying != flying;
}

/// 지금 날아가는 선의 이름과 색
class _NameChip extends StatelessWidget {
  const _NameChip({required this.preset});

  final TrajectoryPreset preset;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: BsColors.videoOverlayFill,
        borderRadius: BorderRadius.circular(BsRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BsSpacing.md,
          vertical: BsSpacing.sm,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                color: preset.style.color,
                shape: BoxShape.circle,
              ),
              child: const SizedBox.square(dimension: BsSizes.legendDot),
            ),
            const SizedBox(width: BsSpacing.sm),
            Text(preset.name, style: BsTypography.caption),
          ],
        ),
      ),
    );
  }
}
