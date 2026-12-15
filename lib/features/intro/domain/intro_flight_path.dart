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

  // 낮게 빠르게 떠나 길게 오르고(정점은 시간의 약 62%) 뒤쪽에서 더 가파르게 내려옴 (같은 시간 간격 9점)
  static const List<Offset> _positions = <Offset>[
    teePosition,
    Offset(0.27, 0.64),
    Offset(0.37, 0.53),
    Offset(0.47, 0.45),
    Offset(0.56, 0.40),
    Offset(0.64, 0.38),
    Offset(0.71, 0.41),
    Offset(0.755, 0.50),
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
  // 착지 뒤 한 번 튀고 굴러 목표 고리 옆에 멈추는 구간 끝, 튐 높이(장면 높이 비율)와 구른 거리(장면 폭 비율, 고리에 닿지 않는 거리)
  static const double settleEnd = 0.8;
  static const double bounceHeightRatio = 0.035;
  static const double rollDistanceRatio = 0.093;

  /// 시간선 > 착지 뒤 공이 쉬는 크기로 커지는 정도 (0 착지 크기 > 1 쉬는 크기)
  static double settleProgressAt(double timelineValue) =>
      Curves.easeOut.transform(
        ((timelineValue - flightEnd) / (settleEnd - flightEnd)).clamp(0.0, 1.0),
      );

  /// 시간선 > 착지 뒤 공의 자리 변화 (한 번 튐 + 굴러 멈춤, 착지 전은 0)
  static Offset settleOffsetAt(double timelineValue) {
    final double settle =
        ((timelineValue - flightEnd) / (settleEnd - flightEnd)).clamp(0.0, 1.0);
    return Offset(
      rollDistanceRatio * Curves.easeOut.transform(settle),
      -bounceHeightRatio * 4 * settle * (1 - settle),
    );
  }

  /// 시간선 > 날아감 진행률(0..1): 시간에 비례, 곡선이 포물선이라 정점에서 느리고 떠나고 닿을 때 빠름
  static double flightProgressAt(double timelineValue) =>
      ((timelineValue - lookEnd) / (flightEnd - lookEnd)).clamp(0.0, 1.0);

  /// 비행 진행률(0..1) > 영상 시각
  static Duration timeAt(double flightProgress) => Duration(
    microseconds:
        (flightDuration.inMicroseconds * flightProgress.clamp(0.0, 1.0))
            .round(),
  );
}
