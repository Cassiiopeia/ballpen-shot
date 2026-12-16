import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_placement.dart';
import '../../support/table_test_runner.dart';

// 400x200 화면, 판 100x50, 가장자리 10: 왼쪽 10 · 오른쪽 290, 위 10 · 아래 140
const Rect _topLeft = Rect.fromLTWH(0, 0, 150, 60);
const Rect _topRight = Rect.fromLTWH(250, 0, 150, 60);

void _expectOrigin(List<Rect> avoidedAreas, Offset expected) => expect(
  ShotScorecardPlacement.findOrigin(
    canvasSize: const Size(400, 200),
    plateSize: const Size(100, 50),
    preferred: ScorecardPlacement.top,
    horizontalLefts: const <double>[10, 290],
    edgeInset: 10,
    avoidedAreas: avoidedAreas,
  ),
  expected,
);

void main() {
  testRows('스코어 판 자리: 겹치면 같은 높이 반대 가로 > 반대 높이', <String, void Function()>{
    '비어 있으면 고른 자리': () => _expectOrigin(<Rect>[], const Offset(10, 10)),
    '왼쪽 위가 막히면 오른쪽 위': () =>
        _expectOrigin(<Rect>[_topLeft], const Offset(290, 10)),
    '위가 모두 막히면 왼쪽 아래': () =>
        _expectOrigin(<Rect>[_topLeft, _topRight], const Offset(10, 140)),
  });
}
