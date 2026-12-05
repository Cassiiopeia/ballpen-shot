import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_chain_tail_trimmer.dart';
import 'package:flutter_test/flutter_test.dart';

/// (프레임, x, y) 목록 > 연쇄 점 (확률 고정)
List<FlightChainPoint> _chain(List<(int, double, double)> points) =>
    <FlightChainPoint>[
      for (final (int frame, double x, double y) in points)
        (frame: frame, x: x, y: y, probability: 0.5),
    ];

void main() {
  test('감속하며 휘는 정상 비행(놓친 프레임 포함)은 끝까지 유지', () {
    // 이탈 직후 빠르게 솟고 점점 느려지며 오른쪽으로 휨, 중간 5프레임 놓침
    final List<FlightChainPoint> chain = _chain(<(int, double, double)>[
      for (int frame = 1; frame <= 30; frame++)
        if (frame < 14 || frame > 18)
          (
            frame,
            540 + 0.04 * frame * frame,
            1400 - 60.0 * frame + 0.9 * frame * frame,
          ),
    ]);
    expect(FlightChainTailTrimmer.countReachablePrefix(chain), chain.length);
  });

  test('정점 근처 느린 공의 봉우리 흔들림(3px)은 버리지 않음', () {
    final List<FlightChainPoint> chain = _chain(<(int, double, double)>[
      for (int frame = 1; frame <= 20; frame++)
        (frame, 780 + (frame.isEven ? 3 : 0), 520 - 1.2 * frame),
    ]);
    expect(FlightChainTailTrimmer.countReachablePrefix(chain), chain.length);
  });

  test('느린 정점에서 3프레임 뒤 반대쪽으로 튄 점부터 버림 (구름 가장자리 연결, f2b2b468)', () {
    // 현장 피드백 f2b2b468 연쇄 끝 (원본 px): 1.4px/프레임 공 > 구름 조각을 따라 왼쪽으로 가속
    final List<FlightChainPoint> chain = _chain(<(int, double, double)>[
      (497, 785.4, 527.1),
      (502, 785.2, 514.5),
      (503, 784.7, 513.4),
      (504, 784.1, 511.9),
      (507, 763.6, 520.6),
      (511, 722.0, 530.3),
      (517, 607.3, 526.3),
      (524, 277.3, 495.0),
      (526, 206.7, 468.1),
    ]);
    expect(FlightChainTailTrimmer.countReachablePrefix(chain), 4);
    expect(FlightChainTailTrimmer.trim(chain).last.frame, 504);
  });

  test('정점에서 7프레임 놓친 뒤 중력대로 내려오는 점은 유지 (564cb4f2, #227)', () {
    // 현장 피드백 564cb4f2 연쇄 (원본 px): 정점 649 > 7프레임 놓침 > 653 부터 하강
    final List<FlightChainPoint> chain = _chain(<(int, double, double)>[
      (15, 661, 704),
      (16, 662, 693),
      (17, 662, 683),
      (18, 662, 675),
      (19, 663, 668),
      (20, 663, 663),
      (21, 663, 658),
      (22, 663, 654),
      (23, 663, 651),
      (24, 664, 649),
      (31, 665, 653),
      (32, 665, 656),
      (34, 666, 661),
      (35, 666, 665),
      (36, 667, 669),
    ]);
    expect(FlightChainTailTrimmer.countReachablePrefix(chain), chain.length);
  });

  test('최근 속도를 잴 수 없는 앞 점(4개)은 판정 없이 유지', () {
    final List<FlightChainPoint> chain = _chain(<(int, double, double)>[
      (1, 540, 1400),
      (2, 545, 1340),
      (3, 900, 1000),
      (4, 100, 300),
    ]);
    expect(FlightChainTailTrimmer.trim(chain), chain);
  });
}
