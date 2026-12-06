import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_continuation_tail_trimmer.dart';
import 'package:flutter_test/flutter_test.dart';

FlightChainPoint _point(int frame, double x, double y) =>
    (frame: frame, x: x, y: y, probability: 0.5);

({double x, double y}) _pixelOf(FlightChainPoint point) =>
    (x: point.x, y: point.y);

void main() {
  test('내려오다 전깃줄에 붙어 멈춘 끝은 버림 (#233)', () {
    final List<FlightChainPoint> chain = <FlightChainPoint>[
      _point(100, 533, 560),
      _point(101, 533, 560),
      _point(102, 535, 568),
      _point(106, 539, 587),
      _point(114, 534, 610),
      _point(115, 534, 611),
      _point(116, 535, 610),
    ];
    expect(
      FlightContinuationTailTrimmer.trim(
        chain,
        fromFrame: 90,
        framePixelOf: _pixelOf,
      ),
      chain.sublist(0, 5),
    );
  });

  test('빨라지며 내려오는 공과 원본 추적 범위 안 점은 그대로', () {
    final List<FlightChainPoint> descending = <FlightChainPoint>[
      for (int frame = 0; frame < 12; frame++)
        _point(frame, 600, 800 + 3.0 * frame + 0.5 * frame * frame),
    ];
    expect(
      FlightContinuationTailTrimmer.trim(
        descending,
        fromFrame: 0,
        framePixelOf: _pixelOf,
      ),
      descending,
    );
    final List<FlightChainPoint> stalledInsideRange = <FlightChainPoint>[
      ...descending,
      _point(12, 600, descending.last.y),
    ];
    expect(
      FlightContinuationTailTrimmer.trim(
        stalledInsideRange,
        fromFrame: 12,
        framePixelOf: _pixelOf,
      ),
      stalledInsideRange,
    );
  });

  test('긴 놓침 뒤 등속 외삽에서 크게 벗어난 점은 버림 (jp_1128_115723 best, #233)', () {
    final List<FlightChainPoint> chain = <FlightChainPoint>[
      _point(100, 516, 489),
      _point(101, 518, 491),
      _point(102, 518, 493),
      _point(103, 519, 495),
      _point(104, 520, 501),
      _point(113, 480, 597),
    ];
    expect(
      FlightContinuationTailTrimmer.trim(
        chain,
        fromFrame: 90,
        framePixelOf: _pixelOf,
      ),
      chain.sublist(0, 5),
    );
  });
}
