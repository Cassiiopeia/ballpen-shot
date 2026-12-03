import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_scene_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';

/// 시험용 장면 소스: 반복 없는 무늬를 프레임마다 카메라 변환으로 본 회색 프레임 (원본 해상도 계약)
/// noiseStartIndex 이후 프레임은 상관없는 잡음 (정합 실패 재현)
class SyntheticSceneSource implements SwingFrameSource, SwingSceneSource {
  SyntheticSceneSource({required this.cameraAt, this.noiseStartIndex});

  static const int width = 540, height = 960;
  static const double framesPerSecond = 30;

  // 프레임 번호 > 기준 좌표 > 그 프레임 좌표 변환
  final PlaneTransform Function(int frameIndex) cameraAt;
  final int? noiseStartIndex;

  @override
  Future<SwingVideoInfo> readVideoInfo() => throw UnimplementedError();

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) => throw UnimplementedError();

  @override
  Future<SourceSize> readSourceSize() async => (width: width, height: height);

  @override
  Future<List<GrayFrame>> readSceneFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) async => <GrayFrame>[
    for (final int frameIndex in frameIndices) _render(frameIndex),
  ];

  GrayFrame _render(int frameIndex) {
    final Uint8List pixels = Uint8List(width * height);
    final int? noiseStart = noiseStartIndex;
    if (noiseStart != null && frameIndex >= noiseStart) {
      final math.Random random = math.Random(frameIndex);
      for (int index = 0; index < pixels.length; index++) {
        pixels[index] = random.nextInt(256);
      }
    } else {
      final PlaneTransform toReference = cameraAt(frameIndex).inverted;
      for (int row = 0; row < height; row++) {
        for (int column = 0; column < width; column++) {
          final ({double x, double y}) point = toReference.apply(
            column.toDouble(),
            row.toDouble(),
          );
          pixels[row * width + column] = _texture(
            point.x,
            point.y,
          ).round().clamp(0, 255);
        }
      }
    }
    return GrayFrame(
      width: width,
      height: height,
      pixels: pixels,
      timeSeconds: frameIndex / framesPerSecond,
    );
  }

  /// 여러 크기의 격자 난수를 부드럽게 이은 무늬
  static double _texture(double x, double y) =>
      40 + 80 * _noise(x, y, 48) + 70 * _noise(x, y, 17) + 40 * _noise(x, y, 7);

  static double _noise(double x, double y, int cell) {
    double corner(int column, int row) {
      final int mixed =
          (column * 374761393 + row * 668265263 + cell) & 0x7fffffff;
      return (((mixed ^ (mixed >> 13)) * 1274126177) & 0xffff) / 0xffff;
    }

    final double gridX = x / cell, gridY = y / cell;
    final int column = gridX.floor(), row = gridY.floor();
    final double partX = gridX - column, partY = gridY - row;
    final double top =
        corner(column, row) * (1 - partX) + corner(column + 1, row) * partX;
    final double bottom =
        corner(column, row + 1) * (1 - partX) +
        corner(column + 1, row + 1) * partX;
    return top * (1 - partY) + bottom * partY;
  }
}
