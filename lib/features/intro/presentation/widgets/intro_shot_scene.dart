import 'package:ballpen_shot/features/intro/presentation/widgets/course_line_timeline.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fairway_stage.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 첫 실행 장면: 티 위의 공이 페어웨이로 날아가며 선이 그려짐, 선 모양이 바뀌면 다시 침
/// 동작 줄이기면 날아가는 장면 없이 완성된 선
class IntroShotScene extends StatefulWidget {
  const IntroShotScene({
    super.key,
    required this.style,
    required this.description,
  });

  final TrajectoryStyle style;
  // 화면을 읽어 주는 기능용 설명
  final String description;

  @override
  State<IntroShotScene> createState() => _IntroShotSceneState();
}

class _IntroShotSceneState extends State<IntroShotScene>
    with SingleTickerProviderStateMixin {
  // 공 자리에서 올라 깃발 옆에 내리는 선 (선 칸 비율)
  static const List<Offset> _flightPath = <Offset>[
    Offset(0.500, 0.626),
    Offset(0.501, 0.498),
    Offset(0.511, 0.379),
    Offset(0.536, 0.289),
    Offset(0.579, 0.232),
    Offset(0.631, 0.232),
    Offset(0.672, 0.275),
    Offset(0.697, 0.325),
    Offset(0.713, 0.379),
  ];
  // 착지 때 공이 작아지는 정도 (출발 1 > 착지 1/17)
  static const double _depthShrink = 16;

  static final TrajectoryCurve _curve = TrajectoryCurve.fromPoints(
    <TrajectoryPoint>[
      for (int index = 0; index < _flightPath.length; index++)
        TrajectoryPoint(
          time:
              TrajectoryPainter.previewFlightDuration *
              (index / (_flightPath.length - 1)),
          position: _flightPath[index],
        ),
      // 점을 그대로 지나감: 선 출발점이 티 가운데
    ],
    isSmoothFollowing: true,
  );

  late final AnimationController _swing = AnimationController(
    vsync: this,
    duration: CourseLineTimeline.durationFor(false),
  );
  // 시간 > 선 진행값 (자동 페이드면 착지 뒤 사라졌다가 다시 그려짐)
  late final Animation<double> _flight = _swing.drive(
    CourseLineTimeline(() => widget.style.isFadeOutEnabled),
  );
  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 동작 줄이기 값은 첫 화면보다 늦게 올 수 있어 바뀔 때마다 반영 (#751)
    if (BsMotion.isReduced(context)) {
      _swing.value = 1;
    } else if (!_hasStarted) {
      _replay();
    }
    _hasStarted = true;
  }

  @override
  void didUpdateWidget(IntroShotScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.style != widget.style && !BsMotion.isReduced(context)) {
      _replay();
    }
  }

  /// 처음부터 치기: 설치 직후 첫 화면은 그리기 준비로 멈출 수 있어(#697) 그림을 읽고 화면에 나온 뒤 시작
  Future<void> _replay() async {
    _swing
      ..duration = CourseLineTimeline.durationFor(widget.style.isFadeOutEnabled)
      ..value = 0;
    await BsIllustration.precache(context, const <BsIllustrationKind>[
      BsIllustrationKind.introFairway,
      BsIllustrationKind.introBall,
    ]);
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    if (mounted && !BsMotion.isReduced(context)) _swing.forward(from: 0);
  }

  @override
  void dispose() {
    _swing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.description,
      image: true,
      child: AnimatedBuilder(
        animation: _swing,
        builder: (BuildContext context, Widget? child) => _buildStage(),
      ),
    );
  }

  /// 선과 공: 진행값 1 뒤(지워지는 중)에는 공 없음
  Widget _buildStage() {
    final double progress = _flight.value;
    final Duration position =
        TrajectoryPainter.previewFlightDuration * progress;
    return BsFairwayStage(
      line: RepaintBoundary(
        child: CustomPaint(
          painter: TrajectoryPainter(
            curve: _curve,
            style: widget.style,
            readPosition: () => position,
            isFullPathVisible: false,
            repaint: _swing,
          ),
        ),
      ),
      // 출발 전에는 선 출발점 (티 위)
      ballPosition: progress > 1
          ? null
          : _curve.positionAt(position) ?? _flightPath.first,
      ballScale: 1 / (1 + _depthShrink * progress.clamp(0, 1)),
    );
  }
}
