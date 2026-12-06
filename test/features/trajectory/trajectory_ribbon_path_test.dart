import 'dart:math' as math;

import 'package:ballpen_shot/features/trajectory/presentation/trajectory_ribbon_path.dart';
import 'package:flutter_test/flutter_test.dart';

// 가변 폭 띠 외곽선 (#246): 중심선 전부 채움(구멍 없음), 반폭 밖으로 튀어나온 모서리 없음, 끝 모양
void main() {
  // 반지름 60px 반원 위 90점, 폭 16 > 4px로 가늘어짐 (원근)
  final centers = <Offset>[
    for (var index = 0; index < 90; index++)
      Offset(100, 100) +
          Offset(
                math.cos(math.pi * index / 89),
                -math.sin(math.pi * index / 89),
              ) *
              60,
  ];
  final widths = <double>[
    for (var index = 0; index < 90; index++) 16 - 12 * index / 89,
  ];

  for (final cap in TrajectoryRibbonCap.values) {
    test('끝 모양 ${cap.name}: 중심선은 모두 안쪽, 반폭+1.5px 밖은 모두 바깥', () {
      final ribbon = TrajectoryRibbonPath();
      final path = ribbon.build(
        centers: centers,
        widths: widths,
        startCap: cap,
        endCap: cap,
      );
      for (var index = 1; index < centers.length - 1; index++) {
        expect(path.contains(centers[index]), isTrue, reason: 'center $index');
        final radial = (centers[index] - const Offset(100, 100)) / 60;
        for (final side in const <double>[1, -1]) {
          final outside =
              centers[index] + radial * (side * (widths[index] / 2 + 1.5));
          expect(path.contains(outside), isFalse, reason: 'outside $index');
        }
      }
      // 끝 너머: round·square는 반폭까지 덮고, butt는 덮지 않음
      final headDirection = centers.last - centers[centers.length - 2];
      final beyondHead =
          centers.last +
          headDirection / headDirection.distance * (widths.last / 2 - 0.5);
      expect(path.contains(beyondHead), cap != TrajectoryRibbonCap.butt);
    });
  }

  test('점 1개(길이 0 구간)는 둥근 점, 머리 바로 뒤 짧은 조각이 있어도 끝 방향이 뒤집히지 않음', () {
    final ribbon = TrajectoryRibbonPath();
    final dot = ribbon.build(
      centers: const <Offset>[Offset(10, 10), Offset(10.1, 10)],
      widths: const <double>[6, 6],
      startCap: TrajectoryRibbonCap.round,
      endCap: TrajectoryRibbonCap.round,
    );
    expect(dot.contains(const Offset(12.5, 10)), isTrue);
    final path = ribbon.build(
      centers: const <Offset>[Offset(0, 0), Offset(20, 0), Offset(20.4, 0.3)],
      widths: const <double>[6, 6, 6],
      startCap: TrajectoryRibbonCap.square,
      endCap: TrajectoryRibbonCap.square,
    );
    // 평평한 끝이 진행 방향(+x)에 수직: 머리 앞 2px·옆 2.5px 안쪽
    expect(path.contains(const Offset(22.2, 2.5)), isTrue);
    expect(path.contains(const Offset(22.2, -2.2)), isTrue);
  });
}
