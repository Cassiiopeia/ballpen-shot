// 첫 실행 영상의 공 길: 앱의 비행 적분(BallFlightSimulator)을 실제 드라이버 값으로 > JSON (미터, 초)
// 실행: dart run tool/intro_flight_samples.dart > flight.json (tool/intro_drive_scene.py 가 읽음, 출력 앞의 빌드 안내 글은 건너뜀)
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/domain/ball_flight_simulator.dart';

void main() {
  // 드라이버 페이드: 공 속도 68m/s, 발사각 11도, 백스핀 2500rpm, 출발 왼쪽 3.5도, 옆 휨 0.32
  // 착지 지면 15m 아래 (높은 티에서 내려치는 홀)
  const double speed = 68;
  const double elevation = 11 * math.pi / 180;
  const double heading = -3.5 * math.pi / 180;
  final List<FlightSample> samples = BallFlightSimulator.simulate(
    startPosition: (right: 0, up: 0, forward: 0),
    startVelocity: (
      right: speed * math.cos(elevation) * math.sin(heading),
      up: speed * math.sin(elevation),
      forward: speed * math.cos(elevation) * math.cos(heading),
    ),
    backspinRpm: 2500,
    sideLiftRatio: 0.32,
    groundUpMeters: -15,
  );
  stdout.write(
    jsonEncode(<List<double>>[
      for (final FlightSample sample in samples)
        <double>[
          sample.elapsedSeconds,
          sample.position.right,
          sample.position.up,
          sample.position.forward,
        ],
    ]),
  );
}
