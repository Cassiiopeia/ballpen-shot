import 'package:flutter/animation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_course_swing_golfer.dart';

/// 첫 실행 장면의 시간(0~1) > 선 진행값
/// 임팩트 > 비행 > (자동 페이드) 유지 > 출발점부터 지움 > 잠깐 비움 > 다시 그림
class CourseLineTimeline extends Animatable<double> {
  CourseLineTimeline(this.isFadeOutEnabled);

  final bool Function() isFadeOutEnabled;

  // 임팩트 뒤 착지까지, 페이드 없는 한 번의 전체 (골퍼 복귀까지), 다 지운 뒤 빈 시간, 다시 그리는 시간 (초)
  static const double _flightSeconds = 1.5;
  static const double _plainSeconds = 2.4;
  static const double _emptySeconds = 0.3;
  static const double _redrawSeconds = 0.6;

  static const double _landingSeconds =
      BsCourseSwingGolfer.impactSeconds + _flightSeconds;

  // 착지부터 다 지워질 때까지 (유지 + 지우기)
  static double get _fadeSeconds =>
      TrajectoryFadeOut.duration.inMilliseconds /
      Duration.millisecondsPerSecond;

  static double _secondsFor(bool isFadeOutEnabled) => isFadeOutEnabled
      ? _landingSeconds + _fadeSeconds + _emptySeconds + _redrawSeconds
      : _plainSeconds;

  static Duration durationFor(bool isFadeOutEnabled) => Duration(
    milliseconds:
        (_secondsFor(isFadeOutEnabled) * Duration.millisecondsPerSecond)
            .round(),
  );

  @override
  double transform(double t) {
    final bool isFading = isFadeOutEnabled();
    final double seconds = t * _secondsFor(isFading);
    if (seconds <= BsCourseSwingGolfer.impactSeconds) return 0;
    if (seconds < _landingSeconds) {
      return Curves.easeOut.transform(
        (seconds - BsCourseSwingGolfer.impactSeconds) / _flightSeconds,
      );
    }
    if (!isFading) return 1;
    final double afterLanding = seconds - _landingSeconds;
    if (afterLanding < _fadeSeconds + _emptySeconds) {
      // 착지 뒤 지난 시간을 선의 비행 시간 단위로
      return 1 +
          afterLanding *
              Duration.microsecondsPerSecond /
              TrajectoryPainter.previewFlightDuration.inMicroseconds;
    }
    return Curves.easeOut.transform(
      ((afterLanding - _fadeSeconds - _emptySeconds) / _redrawSeconds).clamp(
        0,
        1,
      ),
    );
  }
}
