import 'dart:math' as math;

import 'package:ballpen_shot/features/intro/presentation/widgets/course_line_timeline.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/components/bs_course_swing_golfer.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 첫 실행 장면: 밤하늘 아래 코스에서 골퍼가 치고 선이 날아감, 선 모양이 바뀌면 다시 침
/// 동작 줄이기면 치는 장면 없이 완성된 선
class IntroShotScene extends StatefulWidget {
  const IntroShotScene({
    super.key,
    required this.style,
    required this.description,
    this.maximumLineHeightFactor = 1.7,
    this.lineHeightFill = 1,
  });

  final TrajectoryStyle style;
  // 화면을 읽어 주는 기능용 설명
  final String description;

  // 장면이 코스보다 높을 때 선이 올라가는 높이 배수의 상한
  final double maximumLineHeightFactor;

  // 장면 높이 / 코스 높이에 곱해 선을 더 높이 올리는 배율
  final double lineHeightFill;

  @override
  State<IntroShotScene> createState() => _IntroShotSceneState();
}

class _IntroShotSceneState extends State<IntroShotScene>
    with SingleTickerProviderStateMixin {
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

  /// 처음부터 치기: 설치 직후 첫 화면은 그리기 준비로 멈출 수 있어(#697) 화면에 나온 뒤 시작
  Future<void> _replay() async {
    _swing
      ..duration = CourseLineTimeline.durationFor(widget.style.isFadeOutEnabled)
      ..value = 0;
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
      child: ColoredBox(
        color: BsColors.courseSky,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double courseHeight =
                constraints.maxWidth / TrajectoryCourse.aspectRatio;
            // 위 하늘이 남는 만큼 선을 높게
            final double lineHeightFactor = math.max(
              1,
              math.min(
                widget.maximumLineHeightFactor,
                widget.lineHeightFill * constraints.maxHeight / courseHeight,
              ),
            );
            return Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: constraints.maxWidth,
                height: courseHeight,
                child: AnimatedBuilder(
                  animation: _swing,
                  builder: (BuildContext context, Widget? child) =>
                      TrajectoryCourse(
                        style: widget.style,
                        progress: _flight,
                        lineHeightFactor: lineHeightFactor,
                        background: BsCourseSwingGolfer(
                          swingSeconds:
                              _swing.value *
                              _swing.duration!.inMilliseconds /
                              Duration.millisecondsPerSecond,
                        ),
                      ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
