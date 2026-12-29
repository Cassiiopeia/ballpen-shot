import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/home_tee_story_memory.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 빈 홈 장면: 티 위의 공 > 빛 > 출발 > 고른 선 모양의 결과 선 > 빈 티 > 다시 놓임 (앱 실행당 한 번)
/// 이후 공 위의 빛만 반복, 동작 줄이기면 공이 놓인 정지 장면, 화면이 가려지면 TickerMode 로 멈춤
class HomeTeeScene extends ConsumerStatefulWidget {
  const HomeTeeScene({super.key});

  @override
  ConsumerState<HomeTeeScene> createState() => _HomeTeeSceneState();
}

class _HomeTeeSceneState extends ConsumerState<HomeTeeScene>
    with TickerProviderStateMixin {
  // 장면 좌표계 (tool/home_tee_scene.py 렌더 780x1200 의 절반), 바닥 그림은 같은 높이에 더 넓음
  static const double _sceneWidth = 390;
  static const Size _sceneSize = Size(_sceneWidth, 600);
  static const double _groundWidth = 624;
  // 공 자리: 장면 대비 비율 (렌더 도구가 출력하는 값)
  static const Offset _ballCenter = Offset(0.5, 0.6617);
  static const Size _ballFraction = Size(0.3795, 0.2433);

  // 장면 순서 (밀리초, 전체 BsMotion.homeTeeStory)
  static const (int, int) _lightSpan = (1200, 2400);
  static const (int, int) _departSpan = (2400, 2700);
  static const (int, int) _lineSpan = (2450, 4300);
  static const int _lineHoldEnd = 5600;
  static const (int, int) _lineFadeSpan = (5600, 6100);
  static const (int, int) _dropSpan = (6150, 6650);
  static const (int, int) _bounceSpan = (6650, 7000);

  // 출발 흐림: 진행 방향(위)으로 늘어나며 작아지는 옅은 공 한 개
  static const double _departReach = 0.22;
  static const double _departStretch = 1.5;
  static const double _departNarrow = 0.34;
  static const double _departOpacity = 0.75;
  static const ({double x, double y}) _departBlur = (x: 2, y: 16);
  // 다시 놓일 때 내려오는 높이, 한 번 튐 높이 (장면 좌표)
  static const double _dropHeight = 26;
  static const double _bounceHeight = 4;
  // 공 위 빛: 띠 반폭, 밝기, 지나가는 범위
  static const double _lightHalfWidth = 0.3;
  static const double _lightAlpha = 0.45;
  // 선의 빛이 땅에 비치는 정도, 가운데 자리와 반경
  static const double _glowAlpha = 0.12;
  static const Alignment _glowCenter = Alignment(0, 0.84);
  static const double _glowRadius = 0.45;

  // 결과 선이 지나는 점 (장면 대비 비율): 공이 있던 자리에서 위로, 멀리 작아지며 내려앉음
  static final TrajectoryCurve _curve = TrajectoryCurve.fromPoints(
    <TrajectoryPoint>[
      for (final (int index, Offset position) in const <Offset>[
        Offset(0.5, 0.78),
        Offset(0.5, 0.66),
        Offset(0.475, 0.47),
        Offset(0.43, 0.28),
        Offset(0.48, 0.14),
        Offset(0.62, 0.09),
        Offset(0.76, 0.16),
        Offset(0.84, 0.27),
      ].indexed)
        TrajectoryPoint(
          time: Duration(milliseconds: 400 * index),
          position: position,
        ),
    ],
  );

  late final AnimationController _story = AnimationController(
    vsync: this,
    duration: BsMotion.homeTeeStory,
  );
  late final AnimationController _light = AnimationController(
    vsync: this,
    duration: BsMotion.lightSweepPeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 동작 줄이기: 처음 모습(공이 놓인 장면)에 멈춤
    if (BsMotion.isReduced(context)) {
      _story.reset();
      _light.reset();
      return;
    }
    if (_story.isAnimating || _light.isAnimating) return;
    if (_story.value == 0 &&
        ref.read(homeTeeStoryMemoryProvider).takeFirstPlay()) {
      unawaited(_playStoryThenLight());
    } else {
      _story.value = 1;
      unawaited(_light.repeat());
    }
  }

  Future<void> _playStoryThenLight() async {
    // 중간에 화면이 사라지면 orCancel 이 끝내 빛을 시작하지 않음
    try {
      await _story.forward().orCancel;
    } on TickerCanceled {
      return;
    }
    if (mounted) unawaited(_light.repeat());
  }

  @override
  void dispose() {
    _story.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TrajectoryStyle style = ref.watch(newVideoStyleProvider);
    return ExcludeSemantics(
      child: FittedBox(
        alignment: Alignment.bottomCenter,
        child: SizedBox.fromSize(
          size: _sceneSize,
          child: RepaintBoundary(
            child: Stack(
              // 바닥 그림은 장면 밖 옆까지 그림
              clipBehavior: Clip.none,
              children: <Widget>[
                const Positioned(
                  top: 0,
                  bottom: 0,
                  left: (_sceneWidth - _groundWidth) / 2,
                  width: _groundWidth,
                  child: RepaintBoundary(
                    child: BsIllustration.fill(
                      kind: BsIllustrationKind.homeTeeGround,
                    ),
                  ),
                ),
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: Listenable.merge(<Listenable>[_story, _light]),
                    builder: (BuildContext context, Widget? _) => Stack(
                      children: <Widget>[..._buildLine(style), ?_buildBall()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double get _elapsedMilliseconds =>
      _story.value * BsMotion.homeTeeStory.inMilliseconds;

  /// 구간 안 진행 0..1 (앞이면 0, 지났으면 1)
  double _progressOf((int, int) span) =>
      ((_elapsedMilliseconds - span.$1) / (span.$2 - span.$1)).clamp(0, 1);

  /// 땅에 비친 빛 + 결과 선 (공 뒤에 그리고, 공이 내려오기 전에 사라짐)
  List<Widget> _buildLine(TrajectoryStyle style) {
    final double drawn = BsMotion.curve.transform(_progressOf(_lineSpan));
    final double opacity = 1 - _progressOf(_lineFadeSpan);
    if (drawn == 0 || opacity == 0) return const <Widget>[];
    return <Widget>[
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: _glowCenter,
              radius: _glowRadius,
              colors: <Color>[
                style.color.withValues(alpha: _glowAlpha * drawn * opacity),
                BsColors.transparent,
              ],
            ),
          ),
        ),
      ),
      Positioned.fill(
        child: Opacity(
          opacity: opacity,
          child: CustomPaint(
            painter: TrajectoryPainter(
              curve: _curve,
              style: style,
              readPosition: () => _curve.endTime * drawn,
              isFullPathVisible:
                  drawn == 1 && _elapsedMilliseconds < _lineHoldEnd,
              repaint: _story,
            ),
          ),
        ),
      ),
    ];
  }

  /// 지금 시각의 공: 놓임(빛) > 출발 흐림 > 없음 > 내려와 한 번 튐 (null: 공 없음)
  Widget? _buildBall() {
    final double time = _elapsedMilliseconds;
    final bool isFinished = _story.isCompleted;
    if (isFinished || time < _departSpan.$1) {
      return _placeBall(_buildLitBall(isFinished));
    }
    final double departed = _progressOf(_departSpan);
    if (departed < 1) {
      return _placeBall(
        Opacity(
          opacity: _departOpacity * (1 - departed),
          child: ImageFiltered(
            imageFilter: ImageFilter.blur(
              sigmaX: _departBlur.x,
              sigmaY: _departBlur.y,
            ),
            child: Transform.scale(
              scaleX: _departNarrow * (1 - departed / 2),
              scaleY: _departStretch,
              child: const BsIllustration.fill(
                kind: BsIllustrationKind.homeTeeBall,
              ),
            ),
          ),
        ),
        lift: departed * _departReach * _sceneSize.height,
      );
    }
    final double dropped = _progressOf(_dropSpan);
    if (dropped == 0) return null;
    final double bounce =
        math.sin(math.pi * _progressOf(_bounceSpan)) * _bounceHeight;
    return _placeBall(
      Opacity(
        opacity: dropped,
        child: const BsIllustration.fill(kind: BsIllustrationKind.homeTeeBall),
      ),
      lift: (1 - Curves.easeIn.transform(dropped)) * _dropHeight + bounce,
    );
  }

  /// 놓인 공 + 지나가는 빛 (이야기 중에는 정해진 구간 한 번, 끝난 뒤에는 주기 반복)
  Widget _buildLitBall(bool isFinished) {
    const Widget ball = BsIllustration.fill(
      kind: BsIllustrationKind.homeTeeBall,
    );
    final double swept = isFinished
        ? (_light.value / BsMotion.lightSweepTravelFraction).clamp(0, 1)
        : _progressOf(_lightSpan);
    if (swept == 0 || swept == 1) return ball;
    final double center = -_lightHalfWidth + swept * (1 + _lightHalfWidth * 2);
    return ShaderMask(
      blendMode: BlendMode.srcATop,
      shaderCallback: (Rect bounds) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          BsColors.transparent,
          BsColors.lightSweep.withValues(alpha: _lightAlpha),
          BsColors.transparent,
        ],
        stops: <double>[
          (center - _lightHalfWidth).clamp(0, 1),
          center.clamp(0, 1),
          (center + _lightHalfWidth).clamp(0, 1),
        ],
      ).createShader(bounds),
      child: ball,
    );
  }

  /// lift: 티에서 위로 뜬 높이 (장면 좌표)
  Widget _placeBall(Widget ball, {double lift = 0}) => Positioned.fromRect(
    rect: Rect.fromCenter(
      center: Offset(
        _ballCenter.dx * _sceneSize.width,
        _ballCenter.dy * _sceneSize.height - lift,
      ),
      width: _ballFraction.width * _sceneSize.width,
      height: _ballFraction.height * _sceneSize.height,
    ),
    child: ball,
  );
}
