import 'dart:math' as math;
import 'dart:typed_data';

import 'flight_dot_types.dart';
import 'plane_transform.dart';
import 'region_frame.dart';

/// 응답을 계산할 영역 하나: 계산 영역(흐림 여유 포함), 후보를 받는 안쪽 영역
typedef FlightSearchArea = ({PixelRegion computed, PixelRegion core});

/// 추적 가설의 문 원 > 응답을 계산할 직사각형 몇 개 (격자 칸으로 모아 이웃 칸끼리 묶음)
abstract final class FlightSearchAreaPlanner {
  // 묶음 격자 칸 한 변 (px)
  static const int cellPixels = 32;
  // 계산 영역에 더하는 흐림 여유 (px): 국소 잡음 흐림(sigma 15) 3배
  static const int blurMarginPixels = 48;

  /// 문 원(기준 좌표) > 프레임 좌표 칸 묶음 > 영역 목록 (안쪽 영역은 지면 경계 위로 자름)
  static List<FlightSearchArea> plan({
    required List<GateCircle> gates,
    required PlaneTransform referenceToFrame,
    required int frameWidth,
    required int frameHeight,
    required int groundLimitRow,
  }) {
    final int columns = (frameWidth + cellPixels - 1) ~/ cellPixels;
    final int rows =
        (math.min(frameHeight, groundLimitRow) + cellPixels - 1) ~/ cellPixels;
    if (rows <= 0) return const <FlightSearchArea>[];
    final Uint8List occupied = Uint8List(columns * rows);
    final double scale = referenceToFrame.scale;
    for (final GateCircle gate in gates) {
      final ({double x, double y}) center = referenceToFrame.apply(
        gate.x,
        gate.y,
      );
      final double radius = gate.radius * scale;
      final int firstColumn = math.max(
        0,
        ((center.x - radius) / cellPixels).floor(),
      );
      final int lastColumn = math.min(
        columns - 1,
        ((center.x + radius) / cellPixels).floor(),
      );
      final int firstRow = math.max(
        0,
        ((center.y - radius) / cellPixels).floor(),
      );
      final int lastRow = math.min(
        rows - 1,
        ((center.y + radius) / cellPixels).floor(),
      );
      for (int row = firstRow; row <= lastRow; row++) {
        for (int column = firstColumn; column <= lastColumn; column++) {
          occupied[row * columns + column] = 1;
        }
      }
    }
    return _mergeBoxes(
      _componentBoxes(occupied, columns, rows),
      frameWidth,
      frameHeight,
      groundLimitRow,
    );
  }

  /// 이웃(상하좌우) 칸 묶음별 칸 단위 경계 (왼, 위, 오른, 아래: 포함)
  static List<List<int>> _componentBoxes(
    Uint8List occupied,
    int columns,
    int rows,
  ) {
    final List<List<int>> boxes = <List<int>>[];
    final List<int> stack = <int>[];
    for (int start = 0; start < occupied.length; start++) {
      if (occupied[start] != 1) continue;
      final List<int> box = <int>[columns, rows, -1, -1];
      occupied[start] = 2;
      stack.add(start);
      while (stack.isNotEmpty) {
        final int cell = stack.removeLast();
        final int column = cell % columns, row = cell ~/ columns;
        box[0] = math.min(box[0], column);
        box[1] = math.min(box[1], row);
        box[2] = math.max(box[2], column);
        box[3] = math.max(box[3], row);
        for (final int neighbor in <int>[
          if (column > 0) cell - 1,
          if (column < columns - 1) cell + 1,
          if (row > 0) cell - columns,
          if (row < rows - 1) cell + columns,
        ]) {
          if (occupied[neighbor] == 1) {
            occupied[neighbor] = 2;
            stack.add(neighbor);
          }
        }
      }
      boxes.add(box);
    }
    return boxes;
  }

  /// 칸 경계 > px 영역, 여유를 붙인 계산 영역이 겹치면 하나로 합침
  static List<FlightSearchArea> _mergeBoxes(
    List<List<int>> cellBoxes,
    int frameWidth,
    int frameHeight,
    int groundLimitRow,
  ) {
    final List<List<int>> cores = <List<int>>[
      for (final List<int> box in cellBoxes)
        <int>[
          box[0] * cellPixels,
          box[1] * cellPixels,
          math.min(frameWidth, (box[2] + 1) * cellPixels),
          math.min(groundLimitRow, (box[3] + 1) * cellPixels),
        ],
    ];
    bool hasMerged = true;
    while (hasMerged) {
      hasMerged = false;
      for (int first = 0; first < cores.length && !hasMerged; first++) {
        for (int second = first + 1; second < cores.length; second++) {
          if (_isOverlapping(_expand(cores[first]), _expand(cores[second]))) {
            cores[first] = <int>[
              math.min(cores[first][0], cores[second][0]),
              math.min(cores[first][1], cores[second][1]),
              math.max(cores[first][2], cores[second][2]),
              math.max(cores[first][3], cores[second][3]),
            ];
            cores.removeAt(second);
            hasMerged = true;
            break;
          }
        }
      }
    }
    PixelRegion toRegion(List<int> box) => PixelRegion(
      left: math.max(0, box[0]),
      top: math.max(0, box[1]),
      width: math.min(frameWidth, box[2]) - math.max(0, box[0]),
      height: math.min(frameHeight, box[3]) - math.max(0, box[1]),
    );
    return <FlightSearchArea>[
      for (final List<int> core in cores)
        if (core[2] > core[0] && core[3] > core[1])
          (computed: toRegion(_expand(core)), core: toRegion(core)),
    ];
  }

  static List<int> _expand(List<int> box) => <int>[
    box[0] - blurMarginPixels,
    box[1] - blurMarginPixels,
    box[2] + blurMarginPixels,
    box[3] + blurMarginPixels,
  ];

  static bool _isOverlapping(List<int> first, List<int> second) =>
      first[0] < second[2] &&
      second[0] < first[2] &&
      first[1] < second[3] &&
      second[1] < first[3];
}
