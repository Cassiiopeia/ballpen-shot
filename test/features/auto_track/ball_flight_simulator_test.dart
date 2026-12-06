import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/domain/ball_flight_simulator.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';
import 'flight_landing_extrapolation_rows.dart';

/// 평지에서 발사한 공의 캐리(m), 정점 높이(m), 체공 시간(초)
({double carry, double apex, double seconds}) _fly({
  required double speed,
  required double elevationDegrees,
  required double backspinRpm,
}) {
  final double elevation = elevationDegrees * math.pi / 180;
  final List<FlightSample> samples = BallFlightSimulator.simulate(
    startPosition: (right: 0, up: 0, forward: 0),
    startVelocity: (
      right: 0,
      up: speed * math.sin(elevation),
      forward: speed * math.cos(elevation),
    ),
    backspinRpm: backspinRpm,
  );
  double apex = 0;
  for (final FlightSample sample in samples) {
    apex = math.max(apex, sample.position.up);
  }
  return (
    carry: samples.last.position.forward,
    apex: apex,
    seconds: samples.last.elapsedSeconds,
  );
}

void main() {
  // 기준: 투어 평균 표의 공 속도·발사각·스핀 > 캐리·정점 (허용 오차 15%)
  const double tolerance = 0.15;

  testRows('비행 시뮬 표: 클럽별 캐리·정점, 스핀 효과, 착지 외삽 (#249)', <String, void Function()>{
    '드라이버: 74.7m/s, 10.9도, 2686rpm > 캐리 약 251m, 정점 약 29m': () {
      final flight = _fly(
        speed: 74.7,
        elevationDegrees: 10.9,
        backspinRpm: 2686,
      );
      expect(flight.carry, closeTo(251, 251 * tolerance));
      expect(flight.apex, closeTo(29, 29 * tolerance));
    },
    '7번 아이언: 53.6m/s, 16.3도, 7097rpm > 캐리 약 157m, 정점 약 29m': () {
      final flight = _fly(
        speed: 53.6,
        elevationDegrees: 16.3,
        backspinRpm: 7097,
      );
      expect(flight.carry, closeTo(157, 157 * tolerance));
      expect(flight.apex, closeTo(29, 29 * tolerance));
    },
    '피칭 웨지: 45.6m/s, 24.2도, 9304rpm > 캐리 약 124m, 정점 약 27m': () {
      final flight = _fly(
        speed: 45.6,
        elevationDegrees: 24.2,
        backspinRpm: 9304,
      );
      expect(flight.carry, closeTo(124, 124 * tolerance));
      expect(flight.apex, closeTo(27, 27 * tolerance));
    },
    '스핀이 없으면 같은 발사 조건에서 더 낮고 짧게 날아감': () {
      final withSpin = _fly(speed: 60, elevationDegrees: 14, backspinRpm: 4500);
      final withoutSpin = _fly(speed: 60, elevationDegrees: 14, backspinRpm: 0);
      expect(withoutSpin.apex, lessThan(withSpin.apex));
      expect(withoutSpin.carry, lessThan(withSpin.carry));
    },
    ...flightLandingExtrapolationRows(),
  });
}
