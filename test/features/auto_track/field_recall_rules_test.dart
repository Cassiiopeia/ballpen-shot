import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/ball_presence_meter.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_direction_prior.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_finder.dart';
import 'package:flutter_test/flutter_test.dart';

// 시험 프레임 크기 (분석 해상도 비율과 비슷한 세로 영상)
const int _frameWidth = 120;
const int _frameHeight = 200;
// 바닥 밝기와 공 밝기 (회색 단계)
const int _groundBrightness = 90;
const int _ballBrightness = 220;

/// 바닥 위에 밝은 사각 덩어리(공)를 그린 프레임 (left, top, 한 변 픽셀)
GrayFrame _frameWithBlob({
  required int left,
  required int top,
  required int side,
  double timeSeconds = 0,
}) {
  final Uint8List pixels = Uint8List(_frameWidth * _frameHeight)
    ..fillRange(0, _frameWidth * _frameHeight, _groundBrightness);
  for (int row = top; row < top + side; row++) {
    for (int column = left; column < left + side; column++) {
      pixels[row * _frameWidth + column] = _ballBrightness;
    }
  }
  return GrayFrame(
    width: _frameWidth,
    height: _frameHeight,
    pixels: pixels,
    timeSeconds: timeSeconds,
  );
}

void main() {
  group('RestBallFinder 먼 공 (#62)', () {
    test('3x3 열림에 지워지는 2x2 공도 정지 공으로 찾음', () {
      final List<GrayFrame> window = <GrayFrame>[
        for (int frameIndex = 0; frameIndex < 3; frameIndex++)
          _frameWithBlob(left: 60, top: 150, side: 2),
      ];
      final List<BallShape> shapes = RestBallFinder.scanWindow(window);
      expect(shapes, hasLength(1));
      expect(shapes.single.centerX, closeTo(60.5, 0.5));
      expect(shapes.single.centerY, closeTo(150.5, 0.5));
    });

    test('가는 선(1px 굵기)은 먼 공 경로로도 공이 아님', () {
      final Uint8List pixels = Uint8List(_frameWidth * _frameHeight)
        ..fillRange(0, _frameWidth * _frameHeight, _groundBrightness);
      for (int column = 40; column < 44; column++) {
        pixels[150 * _frameWidth + column] = _ballBrightness;
      }
      final GrayFrame frame = GrayFrame(
        width: _frameWidth,
        height: _frameHeight,
        pixels: pixels,
        timeSeconds: 0,
      );
      expect(
        RestBallFinder.scanWindow(<GrayFrame>[frame, frame, frame]),
        isEmpty,
      );
    });
  });

  group('BallPresenceMeter 기준 위치 따라가기 (#62)', () {
    const RestBall restBall = RestBall(
      centerX: 60,
      centerY: 150,
      diameter: 4,
      firstCoarseIndex: 0,
      endCoarseIndex: 3,
    );
    // 프레임마다 1px씩 밀려 4px까지 간 공 (보정 오차)
    final List<GrayFrame> driftingFrames = <GrayFrame>[
      for (int shift = 0; shift <= 4; shift++)
        _frameWithBlob(left: 59 + shift, top: 149, side: 3),
    ];

    test('따라가지 않으면 밀린 공을 놓치고 따라가면 계속 있음', () {
      final BallPresenceSeries fixed = BallPresenceMeter.measure(
        driftingFrames,
        restBall,
      )!;
      final BallPresenceSeries following = BallPresenceMeter.measure(
        driftingFrames,
        restBall,
        maximumDriftPixels: BallPresenceMeter.swingDriftPixels,
      )!;
      expect(fixed.presence.last, lessThan(0.5 * fixed.presence.first));
      expect(
        following.presence.last,
        greaterThan(0.9 * following.presence.first),
      );
    });

    test('공이 떠나면 따라가기 중에도 존재 정도가 떨어짐', () {
      final List<GrayFrame> departedFrames = <GrayFrame>[
        ...driftingFrames.take(3),
        _frameWithBlob(left: 0, top: 0, side: 0),
      ];
      final BallPresenceSeries following = BallPresenceMeter.measure(
        departedFrames,
        restBall,
        maximumDriftPixels: BallPresenceMeter.swingDriftPixels,
      )!;
      expect(following.presence.last, lessThan(0.5 * following.presence[0]));
    });
  });

  group('LaunchDirectionPrior 점 목록 판정', () {
    test('공에서 옆으로 길게 가는 점은 위반, 위로 뜨는 점은 통과', () {
      const List<TimedScreenPoint> sideways = <TimedScreenPoint>[
        (timeSeconds: 1.03, x: 0.52, y: 0.47),
        (timeSeconds: 1.06, x: 0.83, y: 0.43),
      ];
      const List<TimedScreenPoint> upward = <TimedScreenPoint>[
        (timeSeconds: 1.03, x: 0.11, y: 0.45),
        (timeSeconds: 1.06, x: 0.10, y: 0.37),
      ];
      expect(
        LaunchDirectionPrior.findViolationOfPoints(
          ballX: 0.10,
          ballY: 0.53,
          points: sideways,
        ),
        isNotNull,
      );
      expect(
        LaunchDirectionPrior.findViolationOfPoints(
          ballX: 0.10,
          ballY: 0.53,
          points: upward,
        ),
        isNull,
      );
    });
  });
}
