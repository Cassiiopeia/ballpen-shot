import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/align_kernels.dart';
import 'package:ballpen_shot/features/auto_track/domain/frame_warper.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_shift_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:flutter_test/flutter_test.dart';

GrayFrame _noise(math.Random random, int side) => GrayFrame(
  width: side,
  height: side,
  pixels: Uint8List.fromList(<int>[
    for (int index = 0; index < side * side; index++) random.nextInt(256),
  ]),
  timeSeconds: 0,
);

/// 난수 프레임·원근 변환 1건: 변환 결과 + 이동량 (제외 화소 있음·없음)
List<Object> _compute(int seed) {
  final math.Random random = math.Random(seed);
  double near(double value, double spread) =>
      value + (random.nextDouble() - 0.5) * spread;
  final GrayFrame source = _noise(random, 96);
  final WarpedFrame warped = FrameWarper.warp(
    source,
    PlaneTransform(<double>[
      near(1, 0.1), near(0, 0.1), near(0, 20), //
      near(0, 0.1), near(1, 0.1), near(0, 20),
      near(0, 0.001), near(0, 0.001), 1,
    ]),
    left: 0,
    top: 0,
    width: 96,
    height: 96,
  );
  final ShiftPyramid reference = ShiftPyramid.build(source, null);
  return <Object>[
    warped.frame.pixels,
    warped.outside,
    warped.outsideRatio,
    PlaneShiftEstimator.estimate(
      reference,
      ShiftPyramid.build(warped.frame, warped.outside),
    ),
    PlaneShiftEstimator.estimate(
      reference,
      ShiftPyramid.build(_noise(random, 96), null),
    ),
  ];
}

void main() {
  test('화면 정렬 C 계산과 Dart 계산의 값이 같음', () {
    expect(AlignKernels.isUsable, isTrue, reason: 'hook/build.dart 빌드 확인');
    addTearDown(() => AlignKernels.isEnabled = true);
    for (int seed = 0; seed < 40; seed++) {
      AlignKernels.isEnabled = true;
      final List<Object> native = _compute(seed);
      AlignKernels.isEnabled = false;
      expect(native, _compute(seed), reason: 'seed $seed');
    }
  });
}
