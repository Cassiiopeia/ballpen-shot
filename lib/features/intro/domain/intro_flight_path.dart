import 'package:flutter/animation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 소개·분석 장면의 고정 비행 궤적: 앞쪽 왼쪽 티 > 정점 > 멀리 오른쪽 그린 (정규화 좌표, 같은 시간 간격)
/// 실제 편집 화면과 같은 곡선·선 그리기에 넣어 소개가 약속한 선을 그대로 보여 줌
abstract final class IntroFlightPath {
  static const Duration flightDuration = Duration(milliseconds: 1000);

  // 티 자리(공이 놓인 곳)와 착지 자리(깃발 옆 그린), 장면 비율 기준
  static const Offset teePosition = Offset(0.16, 0.8);
  static const Offset landingPosition = Offset(0.8, 0.64);

  static const List<Offset> _positions = <Offset>[
    teePosition,
    Offset(0.27, 0.46),
    Offset(0.4, 0.28),
    Offset(0.52, 0.22),
    Offset(0.64, 0.3),
    Offset(0.73, 0.46),
    landingPosition,
  ];

  static final TrajectoryCurve curve =
      TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        for (int index = 0; index < _positions.length; index++)
          TrajectoryPoint(
            time: flightDuration * (index / (_positions.length - 1)),
            position: _positions[index],
          ),
      ]);

  // 시간선(0..1) 구간 경계: 살펴봄 끝, 날아감 끝
  static const double lookEnd = 0.22;
  static const double flightEnd = 0.62;

  /// 시간선 > 날아감 진행률(0..1, 속도 변화 포함)
  static double flightProgressAt(double timelineValue) =>
      Curves.easeInOutSine.transform(
        ((timelineValue - lookEnd) / (flightEnd - lookEnd)).clamp(0.0, 1.0),
      );

  /// 비행 진행률(0..1) > 영상 시각
  static Duration timeAt(double flightProgress) => Duration(
    microseconds:
        (flightDuration.inMicroseconds * flightProgress.clamp(0.0, 1.0))
            .round(),
  );
}
