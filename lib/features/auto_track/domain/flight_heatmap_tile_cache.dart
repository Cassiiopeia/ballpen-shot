import 'dart:typed_data';

/// 비행 추론 타일 보관: 첫 추적이 만든 타일을 다시 잇기 추적이 씀 (#530)
/// 인스턴스 1개 = 비행 상자·기준 프레임 1조합, 프레임과 추론 상자(위치·크기)가 같을 때만 재사용 > 추론 값이 같음
class FlightHeatmapTileCache {
  FlightHeatmapTileCache({this.maximumBytes = defaultMaximumBytes});

  // 보관 타일 상한 (64MB, 160px 타일 655장, #383 메모리 종료)
  static const int defaultMaximumBytes = 64 * 1024 * 1024;

  final int maximumBytes;
  // (프레임, 추론 상자) > 타일 순번 > 타일
  final Map<FlightInferenceKey, Map<int, Float32List>> _tilesByInference =
      <FlightInferenceKey, Map<int, Float32List>>{};
  int _storedBytes = 0;

  int get storedBytes => _storedBytes;

  /// 요청 타일이 모두 있으면 돌려줌, 하나라도 없으면 null
  Map<int, Float32List>? find(FlightInferenceKey key, List<int> tileIndexes) {
    final Map<int, Float32List>? tiles = _tilesByInference[key];
    if (tiles == null || !tileIndexes.every(tiles.containsKey)) return null;
    return <int, Float32List>{
      for (final int index in tileIndexes) index: tiles[index]!,
    };
  }

  /// 상한 안에서만 보관: 다시 잇기는 앞 프레임부터 읽으므로 먼저 넣은 것을 남김
  void store(FlightInferenceKey key, Map<int, Float32List> tiles) {
    final int bytes = tiles.values.fold(
      0,
      (int sum, Float32List tile) => sum + tile.lengthInBytes,
    );
    if (_tilesByInference.containsKey(key) ||
        _storedBytes + bytes > maximumBytes) {
      return;
    }
    _tilesByInference[key] = tiles;
    _storedBytes += bytes;
  }
}

/// 추론 1회의 입력 식별: 프레임, 비행 상자 좌표의 추론 상자
typedef FlightInferenceKey = ({
  int frame,
  int left,
  int top,
  int right,
  int bottom,
});
