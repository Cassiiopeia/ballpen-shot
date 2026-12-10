import 'package:ballpen_shot/features/auto_track/domain/flight_chain_summary.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_sharp_turn_check.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('사람에 가린 공 대신 잡은 클럽 머리 원호는 원호로 판정 (b7841284 fast 연쇄, #233)', () {
    expect(
      FlightSharpTurnCheck.isClubHeadArc(<FramePixelPoint>[
        (frame: 2, x: 955, y: 648),
        (frame: 4, x: 820, y: 521),
        (frame: 5, x: 744, y: 447),
        (frame: 6, x: 644, y: 385),
        (frame: 7, x: 536, y: 352),
        (frame: 9, x: 263, y: 426),
      ]),
      isTrue,
    );
  });

  test('빠르게 곧게 솟다가 중력으로 조금씩 휘는 공은 원호 아님', () {
    expect(
      FlightSharpTurnCheck.isClubHeadArc(<FramePixelPoint>[
        for (int frame = 1; frame <= 10; frame++)
          (
            frame: frame,
            x: 600 - 20.0 * frame,
            y: 1500 - 60.0 * frame + 1.0 * frame * frame,
          ),
      ]),
      isFalse,
    );
  });

  test('느린 정점 근처 흔들림은 꺾여도 판정하지 않음', () {
    expect(
      FlightSharpTurnCheck.isClubHeadArc(<FramePixelPoint>[
        (frame: 1, x: 500, y: 400),
        (frame: 2, x: 505, y: 398),
        (frame: 3, x: 506, y: 404),
        (frame: 4, x: 512, y: 402),
      ]),
      isFalse,
    );
  });

  test('곧게 날다 뒤에서 급히 꺾이면 꺾인 점까지만 남김', () {
    final List<FramePixelPoint> chain = <FramePixelPoint>[
      for (int frame = 1; frame <= 10; frame++)
        (frame: frame, x: 500 + 10.0 * frame, y: 1500 - 50.0 * frame),
      // 10프레임 뒤 왼쪽으로 급히 꺾임
      (frame: 11, x: 560, y: 1000),
      (frame: 12, x: 520, y: 990),
    ];
    expect(FlightSharpTurnCheck.isClubHeadArc(chain), isFalse);
    expect(FlightSharpTurnCheck.countPointsBeforeSharpTurn(chain), 10);
  });

  test('약한 연쇄는 높이 솟을 때만 버림, 낮은 땅볼과 강한 연쇄는 유지 (#430)', () {
    // 실측: 골프채를 이은 연쇄(232), 낮은 땅볼(153731), 정상 티샷 (프레임 높이 px)
    FlightChainSummary summary(int points, double rise, double peak) =>
        FlightChainSummary(
          pointCount: points,
          risePixels: rise,
          meanPeak: peak,
        );
    expect(summary(6, 1068, 0.26).isWeakHighRise(3840), isTrue);
    expect(summary(7, 53, 0.26).isWeakHighRise(1920), isFalse);
    expect(summary(48, 900, 0.62).isWeakHighRise(1920), isFalse);
  });

  test('급꺾임 없는 짧은 연쇄는 원호 아님, 전체 유지', () {
    final List<FramePixelPoint> chain = <FramePixelPoint>[
      (frame: 1, x: 600, y: 1500),
      (frame: 2, x: 590, y: 1440),
      (frame: 3, x: 580, y: 1381),
    ];
    expect(FlightSharpTurnCheck.isClubHeadArc(chain), isFalse);
    expect(FlightSharpTurnCheck.countPointsBeforeSharpTurn(chain), 3);
  });
}
