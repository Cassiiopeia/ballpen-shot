import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import 'bs_course_swing_golfer.dart';

/// 골프장 장면 바탕: 밤하늘 + 코스(폭 맞춤, 아래 정렬), swing 이 있으면 골퍼가 침
class BsCourseBackdrop extends StatelessWidget {
  const BsCourseBackdrop({super.key, this.swing, this.child});

  // 0~1: 백스윙부터 원래 자세로 돌아올 때까지 (null: 쉬는 자세)
  final Animation<double>? swing;
  // 장면 위에 그릴 것 (선)
  final Widget? child;

  // 골퍼가 치고 원래 자세로 돌아오기까지 (초)
  static const double swingSeconds = 2.4;
  // swing 값 중 공이 맞는 자리
  static const double impactValue =
      BsCourseSwingGolfer.impactSeconds / swingSeconds;
  // 코스 그림 원본 크기 (px)
  static const Size _sourceSize = Size(1024, 576);
  // 그림 안 공이 떠나는 자리 (원본 폭·높이 비율)
  static const Offset _teeRatio = Offset(0.245, 0.855);

  /// 상자 안에서 코스 그림이 놓이는 자리
  static Rect sceneRectFor(Size box) {
    final double height = box.width * _sourceSize.height / _sourceSize.width;
    return Rect.fromLTWH(0, box.height - height, box.width, height);
  }

  /// 상자 좌표의 출발점
  static Offset teeFor(Size box) {
    final Rect scene = sceneRectFor(box);
    return Offset(
      scene.left + scene.width * _teeRatio.dx,
      scene.top + scene.height * _teeRatio.dy,
    );
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double>? flight = swing;
    return ClipRect(
      child: ColoredBox(
        color: BsColors.courseSky,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final Rect scene = sceneRectFor(constraints.biggest);
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Positioned.fromRect(
                  rect: scene,
                  child: flight == null
                      ? const BsCourseSwingGolfer(swingSeconds: 0)
                      : AnimatedBuilder(
                          animation: flight,
                          builder: (BuildContext context, Widget? child) =>
                              BsCourseSwingGolfer(
                                swingSeconds: flight.value * swingSeconds,
                              ),
                        ),
                ),
                ?child,
              ],
            );
          },
        ),
      ),
    );
  }
}
