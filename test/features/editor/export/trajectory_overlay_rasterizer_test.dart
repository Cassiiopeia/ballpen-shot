import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/presentation/export/trajectory_overlay_rasterizer.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

const int _widthPixels = 200;
const int _heightPixels = 100;

/// 왼쪽 위쪽(x 0.1~0.4)에만 그려지는 타구
BallFlight _createLeftSideFlight() {
  return BallFlight(
    points: const <TrajectoryPoint>[
      TrajectoryPoint(time: Duration.zero, position: ui.Offset(0.1, 0.8)),
      TrajectoryPoint(
        time: Duration(milliseconds: 250),
        position: ui.Offset(0.25, 0.3),
      ),
      TrajectoryPoint(
        time: Duration(milliseconds: 500),
        position: ui.Offset(0.4, 0.7),
      ),
    ],
  );
}

/// PNG > (왼쪽 절반, 오른쪽 절반) 투명하지 않은 픽셀 수
Future<(int, int)> _countDrawnPixels(File pngFile) async {
  final ui.Codec codec = await ui.instantiateImageCodec(
    pngFile.readAsBytesSync(),
  );
  final ui.Image image = (await codec.getNextFrame()).image;
  expect((image.width, image.height), (_widthPixels, _heightPixels));
  final ByteData pixels = (await image.toByteData())!;
  var leftCount = 0;
  var rightCount = 0;
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      final int alpha = pixels.getUint8((y * image.width + x) * 4 + 3);
      if (alpha == 0) continue;
      x < image.width ~/ 2 ? leftCount++ : rightCount++;
    }
  }
  return (leftCount, rightCount);
}

void main() {
  late Directory workDirectory;

  setUp(() {
    workDirectory = Directory.systemTemp.createTempSync('overlay_rasterizer');
    addTearDown(() => workDirectory.deleteSync(recursive: true));
  });

  Future<File> rasterize({
    required Duration sampleTime,
    required bool isMirrored,
    String fileName = 'frame.png',
  }) async {
    final File frameFile = File('${workDirectory.path}/$fileName');
    await TrajectoryOverlayRasterizer(
      flights: <BallFlight>[_createLeftSideFlight()],
      style: TrajectoryStyle.fallback,
      isFullPathVisible: false,
    ).rasterizeToFile(
      sampleTime: sampleTime,
      widthPixels: _widthPixels,
      heightPixels: _heightPixels,
      isMirrored: isMirrored,
      filePath: frameFile.path,
    );
    return frameFile;
  }

  test('재생 시각의 궤적을 투명 배경 PNG로 저장 (왼쪽에만 그려짐)', () async {
    late (int, int) drawnPixels;
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      final File frameFile = await rasterize(
        sampleTime: const Duration(milliseconds: 500),
        isMirrored: false,
      );
      drawnPixels = await _countDrawnPixels(frameFile);
    });

    expect(drawnPixels.$1, greaterThan(0));
    expect(drawnPixels.$2, 0);
  });

  test('좌우 반전이면 그림이 오른쪽에 그려짐', () async {
    late (int, int) drawnPixels;
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      final File frameFile = await rasterize(
        sampleTime: const Duration(milliseconds: 500),
        isMirrored: true,
      );
      drawnPixels = await _countDrawnPixels(frameFile);
    });

    expect(drawnPixels.$1, 0);
    expect(drawnPixels.$2, greaterThan(0));
  });

  test('궤적이 나타나기 전 시각은 완전히 투명', () async {
    late (int, int) drawnPixels;
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      // 타구 시작(0)보다 이른 시각은 음수라 만들 수 없으므로, 늦춘 타구로 시험
      final File frameFile = File('${workDirectory.path}/early.png');
      await TrajectoryOverlayRasterizer(
        flights: <BallFlight>[
          BallFlight(
            points: const <TrajectoryPoint>[
              TrajectoryPoint(
                time: Duration(seconds: 1),
                position: ui.Offset(0.1, 0.5),
              ),
              TrajectoryPoint(
                time: Duration(seconds: 2),
                position: ui.Offset(0.4, 0.5),
              ),
            ],
          ),
        ],
        style: TrajectoryStyle.fallback,
        isFullPathVisible: false,
      ).rasterizeToFile(
        sampleTime: const Duration(milliseconds: 500),
        widthPixels: _widthPixels,
        heightPixels: _heightPixels,
        isMirrored: false,
        filePath: frameFile.path,
      );
      drawnPixels = await _countDrawnPixels(frameFile);
    });

    expect(drawnPixels, (0, 0));
  });
}
