import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/auto_track/domain/flight_descent_searcher.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_gap_bridger.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import '../../support/table_test_runner.dart';

// #177 사용자 영상 맞춤 곡선 (기준 프레임 px, t = 임팩트 뒤 초): 꼭대기는 화면 위 밖
const ProjectiveParabola _userArc = ProjectiveParabola(
  originSeconds: 0,
  horizontal: <double>[646, 697],
  vertical: <double>[1250, -4206, 2027],
  depthRate: 0.815,
);

/// 곡선 위 점 (프레임 번호 목록, 30fps), 세로 어긋남(px) 더하기 가능
List<TimedPixelPoint> _pointsOnArc(
  Iterable<int> frames, {
  double verticalOffset = 0,
}) => <TimedPixelPoint>[
  for (final int frame in frames)
    (
      timeSeconds: frame / 30,
      x: _userArc.positionAt(frame / 30).x,
      y: _userArc.positionAt(frame / 30).y + verticalOffset,
    ),
];

FlightGapBridge _bridge({
  required List<TimedPixelPoint> rise,
  required List<TimedPixelPoint> descent,
  bool isSameScene = true,
}) => FlightGapBridger.bridge(
  risePoints: rise,
  descentPoints: descent,
  isSameScene: isSameScene,
  frameLongSidePixels: 1920,
);

// 하강 탐색 합성 프레임 크기 (원본 긴 변 1920 기준 띠)
const int _bandWidth = 120;
const int _bandHeight = 600;

/// 어두운 배경 + (x, y) 중심 4x10 밝은 줄 (공이 없으면 배경만)
GrayFrame _frameWithDot(({double x, double y})? dot) {
  final Uint8List pixels = Uint8List(_bandWidth * _bandHeight)
    ..fillRange(0, _bandWidth * _bandHeight, 40);
  if (dot != null) {
    for (int row = dot.y.round() - 5; row < dot.y.round() + 5; row++) {
      for (
        int column = dot.x.round() - 2;
        column < dot.x.round() + 2;
        column++
      ) {
        if (row < 0 || row >= _bandHeight) continue;
        pixels[row * _bandWidth + column] = 230;
      }
    }
  }
  return GrayFrame(
    width: _bandWidth,
    height: _bandHeight,
    pixels: pixels,
    timeSeconds: 0,
  );
}

/// 순번별 공 위치 > 앞뒤 ±2 비교 후보 점 > 사슬
List<DescentDot> _searchChain(Map<int, ({double x, double y})> dotBySample) {
  final List<int> samples = dotBySample.keys.toList()..sort();
  final Map<int, List<DescentDot>> dotsBySample = <int, List<DescentDot>>{
    for (int sample = samples.first + 2; sample <= samples.last - 2; sample++)
      sample: FlightDescentSearcher.findDots(
        sample: sample,
        previous: _frameWithDot(dotBySample[sample - 2]),
        current: _frameWithDot(dotBySample[sample]),
        next: _frameWithDot(dotBySample[sample + 2]),
        frameLongSidePixels: 1920,
      ),
  };
  return FlightDescentSearcher.linkChain(
    dotsBySample,
    frameLongSidePixels: 1920,
    entryMaximumY: 150,
  );
}

void main() {
  testRows(
    '끊긴 비행 잇기 표 (#177): 투영 포물선 맞춤·신뢰 판정 6개·하강 탐색',
    <String, void Function()>{
      '상승 5점 + 하강 8점이 한 투영 포물선이면 채택, 꼭대기는 빈 구간 안': () {
        final FlightGapBridge bridge = _bridge(
          rise: _pointsOnArc(<int>[1, 2, 4, 5, 6]),
          descent: _pointsOnArc(<int>[56, 57, 58, 59, 60, 61, 62, 63]),
        );
        expect(bridge.rejection, isNull);
        expect(bridge.rmsPixels, lessThan(1));
        // 빈 구간 가운데 곡선은 원래 곡선과 같은 자리 (화면 위 밖 음수 y)
        final ({double x, double y}) middle = bridge.curve!.positionAt(1);
        expect(middle.y, closeTo(_userArc.positionAt(1).y, 2));
        expect(middle.y, lessThan(0));
      },
      '상승만 있거나 하강이 3점이면 잇지 않음 (외삽 금지)': () {
        expect(
          _bridge(
            rise: _pointsOnArc(<int>[1, 2, 4, 5, 6]),
            descent: const <TimedPixelPoint>[],
          ).rejection,
          'too few points',
        );
        expect(
          _bridge(
            rise: _pointsOnArc(<int>[1, 2, 4, 5, 6]),
            descent: _pointsOnArc(<int>[56, 57, 58]),
          ).isTrusted,
          isFalse,
        );
      },
      '사이에 장면 컷이 있으면 잇지 않음': () {
        expect(
          _bridge(
            rise: _pointsOnArc(<int>[1, 2, 4, 5, 6]),
            descent: _pointsOnArc(<int>[56, 57, 58, 59, 60]),
            isSameScene: false,
          ).rejection,
          'scene cut',
        );
      },
      '다른 물체(하강 점이 80px 어긋남)면 오차 판정에서 기각': () {
        final FlightGapBridge bridge = _bridge(
          rise: _pointsOnArc(<int>[1, 2, 4, 5, 6]),
          descent: <TimedPixelPoint>[
            ..._pointsOnArc(<int>[56, 57, 58, 59]),
            ..._pointsOnArc(<int>[60, 61, 62, 63], verticalOffset: 80),
          ],
        );
        expect(bridge.isTrusted, isFalse);
      },
      '하강 쪽도 위로 가는 점이면 꼭대기가 빈 구간 밖이라 기각': () {
        final FlightGapBridge bridge = _bridge(
          rise: _pointsOnArc(<int>[1, 2, 4, 5, 6]),
          descent: _pointsOnArc(<int>[7, 8, 9, 10, 11]),
        );
        expect(bridge.isTrusted, isFalse);
      },
      '하강 탐색: 위에서 들어와 고르게 떨어지는 밝은 줄은 사슬, 정지 점·위로 가는 점은 사슬 아님': () {
        final List<DescentDot> chain =
            _searchChain(<int, ({double x, double y})>{
              for (int sample = 0; sample < 12; sample++)
                sample: (x: 60 + sample * 0.5, y: 20 + sample * 40.0),
            });
        expect(chain.length, greaterThanOrEqualTo(4));
        expect(chain.first.y, lessThan(150));
        expect(
          _searchChain(<int, ({double x, double y})>{
            for (int sample = 0; sample < 12; sample++)
              sample: (x: 60, y: 500 - sample * 40.0),
          }),
          isEmpty,
        );
      },
    },
  );
}
