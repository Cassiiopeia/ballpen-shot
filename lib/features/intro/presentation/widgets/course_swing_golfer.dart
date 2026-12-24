import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';

/// 코스 장면 위 골퍼의 스윙: 백스윙 > 내려치기(임팩트) > 팔로스루, 클럽만 장갑을 축으로 돎
/// 배경·클럽·장갑 3층을 겹쳐 그림, 진행 0은 원본 그림과 같은 자세
class CourseSwingGolfer extends StatelessWidget {
  const CourseSwingGolfer({super.key, required this.swingSeconds});

  // 스윙 시작 뒤 지난 시간 (초)
  final double swingSeconds;

  // 백스윙 끝, 임팩트, 팔로스루 끝 (초)
  static const double _backswingEndSeconds = 0.35;
  static const double impactSeconds = 0.55;
  static const double _followThroughEndSeconds = 0.95;
  // 팔로스루 자세에서 원래 자세로 돌아오는 시작·길이 (초)
  static const double _returnStartSeconds = 1.9;
  static const double _returnDurationSeconds = 0.5;
  // 클럽 회전 각 (도, 음수는 반시계): 백스윙, 임팩트, 팔로스루
  static const double _backswingDegrees = 18;
  static const double _impactDegrees = -215;
  static const double _followThroughDegrees = -330;
  // 내려칠 때 클럽이 늘어나 보이는 배율
  static const double _impactStretch = 1.35;

  // 원본 그림 크기(화소), 층을 잘라 낸 영역, 장갑 축 (brand/generate_course_swing_layers.py 와 같은 값)
  static const Size _sourceSize = Size(1024, 576);
  static const Rect _layerRect = Rect.fromLTWH(30, 310, 160, 170);
  static const Offset _pivot = Offset(128, 442);

  @override
  Widget build(BuildContext context) {
    final ({double degrees, double stretch}) pose = _toClubPose(swingSeconds);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double scale = constraints.maxWidth / _sourceSize.width;
        final Rect layer = Rect.fromLTWH(
          _layerRect.left * scale,
          _layerRect.top * scale,
          _layerRect.width * scale,
          _layerRect.height * scale,
        );
        final Offset pivot = (_pivot - _layerRect.topLeft) * scale;
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            const BsIllustration.fill(
              kind: BsIllustrationKind.courseSwingBackground,
            ),
            Positioned.fromRect(
              rect: layer,
              child: Transform(
                origin: pivot,
                transform: Matrix4.identity()
                  ..rotateZ(pose.degrees * math.pi / 180)
                  ..scaleByDouble(pose.stretch, pose.stretch, 1, 1),
                child: const BsIllustration.fill(
                  kind: BsIllustrationKind.courseSwingClub,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: layer,
              child: const BsIllustration.fill(
                kind: BsIllustrationKind.courseSwingGloves,
              ),
            ),
          ],
        );
      },
    );
  }

  /// 시각(초) > 클럽 각도와 늘임 배율
  static ({double degrees, double stretch}) _toClubPose(double seconds) {
    if (seconds < _backswingEndSeconds) {
      final double ratio = Curves.easeOut.transform(
        seconds / _backswingEndSeconds,
      );
      return (degrees: _backswingDegrees * ratio, stretch: 1);
    }
    if (seconds < impactSeconds) {
      final double ratio = Curves.easeIn.transform(
        (seconds - _backswingEndSeconds) /
            (impactSeconds - _backswingEndSeconds),
      );
      return (
        degrees:
            _backswingDegrees + (_impactDegrees - _backswingDegrees) * ratio,
        stretch: 1 + (_impactStretch - 1) * ratio,
      );
    }
    if (seconds < _returnStartSeconds) {
      final double ratio = Curves.easeOut.transform(
        ((seconds - impactSeconds) /
                (_followThroughEndSeconds - impactSeconds))
            .clamp(0.0, 1.0),
      );
      return (
        degrees:
            _impactDegrees + (_followThroughDegrees - _impactDegrees) * ratio,
        stretch: _impactStretch - (_impactStretch - 1) * ratio,
      );
    }
    final double ratio = Curves.easeInOut.transform(
      ((seconds - _returnStartSeconds) / _returnDurationSeconds).clamp(0.0, 1.0),
    );
    // 한 바퀴(-360도)가 원래 자세
    return (
      degrees:
          _followThroughDegrees + (-360 - _followThroughDegrees) * ratio,
      stretch: 1,
    );
  }
}
