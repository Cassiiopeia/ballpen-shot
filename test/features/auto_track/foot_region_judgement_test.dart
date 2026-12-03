import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/foot_region_locator.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_window.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_input.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

const int _side = 200;
const int _ballDiameter = 15;
const double _framesPerSecond = 30;
// 합성 구간: 타구음 2.0초, 공 이탈 프레임 60
const ImpactWindow _window = ImpactWindow(
  impactSeconds: 2,
  firstFrame: 30,
  previousEndFrame: 56,
  laterStartFrame: 64,
  lastFrame: 90,
);

/// 무늬 있는 지면 위의 밝은 공 한 장 (leftover: 공이 간 뒤 같은 자리에 남는 밝기, hasDarkSide: 공 왼쪽의 어두운 물체)
RegionFrame _frame({
  required bool hasBall,
  int leftover = 0,
  bool hasDarkSide = false,
}) {
  final math.Random random = math.Random(7);
  final Uint8List pixels = Uint8List(_side * _side);
  for (int y = 0; y < _side; y++) {
    for (int x = 0; x < _side; x++) {
      final double distance = math.sqrt(
        math.pow(x - 100, 2) + math.pow(y - 100, 2),
      );
      final int ground = 70 + random.nextInt(30);
      final bool isCenter = distance <= _ballDiameter / 2;
      final bool isDarkObject = hasDarkSide && !isCenter && x < 100;
      pixels[y * _side + x] = isCenter
          ? (hasBall ? 220 : ground + leftover)
          : (isDarkObject ? ground ~/ 4 : ground);
    }
  }
  final GrayFrame plane = GrayFrame(
    width: _side,
    height: _side,
    pixels: pixels,
    timeSeconds: 0,
  );
  return RegionFrame(brightness: plane, blue: plane);
}

VanishedBall? _judge({
  required int? departureFrame,
  int leftover = 0,
  bool hasDarkSide = false,
}) {
  const PixelRegion area = PixelRegion(
    left: 0,
    top: 0,
    width: _side,
    height: _side,
  );
  final RegionFrame before = _frame(hasBall: true, hasDarkSide: hasDarkSide);
  final RegionFrame after = _frame(hasBall: false, leftover: leftover);
  return VanishedBallFinder.findBest(
    VanishedBallInput(
      region: FootRegion(
        window: _window,
        area: area,
        readArea: area,
        shifts: List.filled(_window.frameCount, (x: 0.0, y: 0.0)),
      ),
      frames: <RegionFrame>[
        for (
          int frame = _window.firstFrame;
          frame <= _window.lastFrame;
          frame++
        )
          departureFrame != null && frame >= departureFrame ? after : before,
      ],
      framesPerSecond: _framesPerSecond,
    ),
  );
}

SoundTransient _sound(double seconds, double peakRatio) => (
  timeSeconds: seconds,
  clickScore: 1,
  peakRatio: peakRatio,
  highRatio: 1,
  decayMilliseconds: 10,
);

void main() {
  testRows(
    '발밑 영역 표: 사라진 공만 타구, 남은 공·남은 대비·작은 뒤 소리는 거부',
    <String, void Function()>{
      '타구음 때 사라진 공은 위치와 이탈 프레임을 찾음': () {
        final VanishedBall ball = _judge(departureFrame: 60)!;
        expect(ball.departureFrame, 60);
        expect(ball.x, closeTo(100, 1.5));
        expect(ball.y, closeTo(100, 1.5));
      },
      '연습 스윙: 공이 남으면 타구 아님': () {
        expect(_judge(departureFrame: null), isNull);
      },
      '사라진 자리가 지면 밝기로 돌아오지 않으면 타구 아님': () {
        expect(_judge(departureFrame: 60, leftover: 60), isNull);
      },
      '밝은 점 옆의 어두운 것이 함께 비켜나면 타구 아님 (신발·바지)': () {
        expect(_judge(departureFrame: 60, hasDarkSide: true), isNull);
      },
      '타구 간격 안에서는 가장 큰 타구음의 구간만': () {
        final List<ImpactWindow> windows = ImpactWindow.fromSounds(
          transients: <SoundTransient>[
            _sound(15.2, 1200),
            _sound(11, 300000),
            _sound(21, 200),
          ],
          framesPerSecond: _framesPerSecond,
          totalFrameCount: 900,
        );
        expect(
          windows.map((ImpactWindow window) => window.impactSeconds),
          <double>[11, 21],
        );
      },
    },
  );
}
