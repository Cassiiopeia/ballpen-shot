import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/camera_motion_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_dot_scanner.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_feature_registration.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:flutter_test/flutter_test.dart';

const int _width = 540, _height = 960;

/// 격자점 난수를 부드럽게 이은 값 (반복 없는 무늬)
double _noise(double x, double y, int cell) {
  double corner(int column, int row) {
    final int mixed =
        (column * 374761393 + row * 668265263 + cell) & 0x7fffffff;
    return (((mixed ^ (mixed >> 13)) * 1274126177) & 0xffff) / 0xffff;
  }

  final double gridX = x / cell, gridY = y / cell;
  final int column = gridX.floor(), row = gridY.floor();
  final double partX = gridX - column, partY = gridY - row;
  final double top =
      corner(column, row) * (1 - partX) + corner(column + 1, row) * partX;
  final double bottom =
      corner(column, row + 1) * (1 - partX) +
      corner(column + 1, row + 1) * partX;
  return top * (1 - partY) + bottom * partY;
}

/// 어느 좌표에서도 값이 정해지는 질감 (여러 크기의 난수 무늬)
double _texture(double x, double y) =>
    40 + 80 * _noise(x, y, 48) + 70 * _noise(x, y, 17) + 40 * _noise(x, y, 7);

/// camera: 기준 좌표 > 프레임 좌표인 카메라가 본 무늬
GrayFrame _render(PlaneTransform camera) {
  final PlaneTransform toReference = camera.inverted;
  final Uint8List pixels = Uint8List(_width * _height);
  for (int row = 0; row < _height; row++) {
    for (int column = 0; column < _width; column++) {
      final ({double x, double y}) p = toReference.apply(
        column.toDouble(),
        row.toDouble(),
      );
      pixels[row * _width + column] = _texture(p.x, p.y).round().clamp(0, 255);
    }
  }
  return GrayFrame(
    width: _width,
    height: _height,
    pixels: pixels,
    timeSeconds: 0,
  );
}

/// 화면 여러 점에서 추정 변환과 참 변환의 최대 거리 (px)
double _maximumError(PlaneTransform estimated, PlaneTransform truth) {
  double worst = 0;
  for (final double x in <double>[100, 270, 440]) {
    for (final double y in <double>[150, 480, 800]) {
      final ({double x, double y}) a = estimated.apply(x, y);
      final ({double x, double y}) b = truth.apply(x, y);
      worst = math.max(
        worst,
        math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2)),
      );
    }
  }
  return worst;
}

void main() {
  test('이동·확대가 이어지는 영상 > 두 층 모두 1px 안', () {
    final CameraMotionEstimator estimator = CameraMotionEstimator(
      _render(PlaneTransform.identity),
    );

    for (int step = 1; step <= 6; step++) {
      final PlaneTransform camera = PlaneTransform.translation(
        7.0 * step,
        -4.0 * step,
      ).after(PlaneTransform.zoomAbout(1 + 0.04 * step, 270, 480));

      final CameraPose pose = estimator.estimate(_render(camera));

      expect(_maximumError(pose.far, camera), lessThan(1));
      expect(_maximumError(pose.ground, camera), lessThan(1));
    }
  });

  test('비행 정합(모델 경로·규칙 경로 점 추적): 손떨림·확대·회전이 섞인 영상 > 기준 앞뒤 모든 순번 1px 안', () {
    const int referenceSample = 2;
    final FlightFeatureRegistration registration = FlightFeatureRegistration(
      referenceSample,
    );
    // 규칙 경로: 임팩트 = 기준 순번 (9장으로는 점 응답 단계까지 가지 않아 정합만 확인)
    final FlightDotScanner scanner = FlightDotScanner((
      impactSample: referenceSample,
      referenceSample: referenceSample,
      ballX: 270,
      ballY: 800,
      groundLimitRow: 900,
    ));
    // 순번마다 카메라: 흐르는 이동 + 홀짝 손떨림 ±5px + 확대 + 작은 회전 (기준 순번은 그대로)
    PlaneTransform cameraAt(int sample) {
      final int step = sample - referenceSample;
      final double shake = step == 0 ? 0 : (sample.isOdd ? 5 : -5);
      final double angle = 0.004 * step, zoom = 1 + 0.012 * step;
      final double cosine = zoom * math.cos(angle),
          sine = zoom * math.sin(angle);
      return PlaneTransform.translation(
        6.0 * step + shake,
        -3.0 * step - shake,
      ).after(
        PlaneTransform(<double>[cosine, -sine, 0, sine, cosine, 0, 0, 0, 1]),
      );
    }

    for (int sample = 0; sample < 9; sample++) {
      final GrayFrame frame = _render(cameraAt(sample));
      registration.add(sample, frame);
      scanner.add((sample: sample, brightness: frame, blue: null));
    }

    for (final (String path, Map<int, PlaneTransform> transforms)
        in <(String, Map<int, PlaneTransform>)>[
          ('model', registration.transforms),
          ('rule', scanner.transforms),
        ]) {
      for (int sample = 0; sample < 9; sample++) {
        expect(
          _maximumError(transforms[sample]!, cameraAt(sample)),
          lessThan(1),
          reason: '$path sample $sample',
        );
      }
    }
  });

  test('변환 합성·역변환', () {
    final PlaneTransform transform = PlaneTransform.translation(
      12,
      -3,
    ).after(PlaneTransform.zoomAbout(1.3, 100, 200));

    final ({double x, double y}) moved = transform.apply(40, 50);
    final ({double x, double y}) back = transform.inverted.apply(
      moved.x,
      moved.y,
    );

    expect(back.x, closeTo(40, 1e-9));
    expect(back.y, closeTo(50, 1e-9));
    expect(transform.scale, closeTo(1.3, 1e-9));
  });
}
