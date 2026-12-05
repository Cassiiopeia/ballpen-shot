import 'package:ballpen_shot/features/auto_track/domain/flight_continuation_predictor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('등가속 점은 놓친 구간 뒤 위치를 그대로 맞춤', () {
    // x = 600 + 2t, y = 650 - 3t + 0.5t² (정점 지나 하강)
    final List<FlightFramePoint> points = <FlightFramePoint>[
      for (int frame = 0; frame < 6; frame++)
        (
          frame: frame,
          x: 600 + 2.0 * frame,
          y: 650 - 3.0 * frame + 0.5 * frame * frame,
        ),
    ];
    final ({double x, double y})? predicted =
        FlightContinuationPredictor.predictAt(points, 12);
    expect(predicted!.x, closeTo(624, 1e-6));
    expect(predicted.y, closeTo(650 - 36 + 72, 1e-6));
  });

  test('점이 4개 미만이면 예측하지 않음', () {
    expect(
      FlightContinuationPredictor.predictAt(<FlightFramePoint>[
        (frame: 0, x: 0, y: 0),
        (frame: 1, x: 1, y: 1),
        (frame: 2, x: 2, y: 2),
      ], 5),
      isNull,
    );
  });
}
