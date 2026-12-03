import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/presentation/export/trajectory_overlay_rasterizer.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import '../../../support/table_test_runner.dart';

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

  void resetWorkDirectory() {
    final Directory created = Directory.systemTemp.createTempSync(
      'overlay_rasterizer',
    );
    workDirectory = created;
    addTearDown(() => created.deleteSync(recursive: true));
  }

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

  testRows(
    '겹침 그림 표: 투명 배경, 좌우 반전, 시작 전 투명, 편집 화면과 같은 그림',
    <String, Future<void> Function()>{
      '재생 시각의 궤적을 투명 배경 PNG로 저장 (왼쪽에만 그려짐)': () async {
        resetWorkDirectory();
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
      },
      '좌우 반전이면 그림이 오른쪽에 그려짐': () async {
        resetWorkDirectory();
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
      },
      '궤적이 나타나기 전 시각은 완전히 투명': () async {
        resetWorkDirectory();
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
      },
      '투어 스타일(지면 페이드·가장자리)이 편집 화면 그림과 같게 저장, 출발점은 투명': () async {
        resetWorkDirectory();
        const int tourWidthPixels = 270;
        const int tourHeightPixels = 480;
        final BallFlight flight = BallFlight(
          points: const <TrajectoryPoint>[
            TrajectoryPoint(
              time: Duration.zero,
              position: ui.Offset(0.45, 0.92),
            ),
            TrajectoryPoint(
              time: Duration(milliseconds: 800),
              position: ui.Offset(0.43, 0.36),
            ),
            TrajectoryPoint(
              time: Duration(milliseconds: 2200),
              position: ui.Offset(0.34, 0.2),
            ),
          ],
        );
        final TrajectoryStyle tourStyle = trajectoryPresets.first.style;
        late ByteData savedPixels;
        late ByteData paintedPixels;
        await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
          final File frameFile = File('${workDirectory.path}/tour.png');
          await TrajectoryOverlayRasterizer(
            flights: <BallFlight>[flight],
            style: tourStyle,
            isFullPathVisible: false,
          ).rasterizeToFile(
            sampleTime: const Duration(seconds: 3),
            widthPixels: tourWidthPixels,
            heightPixels: tourHeightPixels,
            isMirrored: false,
            filePath: frameFile.path,
          );
          final ui.Codec codec = await ui.instantiateImageCodec(
            frameFile.readAsBytesSync(),
          );
          final ui.Image savedImage = (await codec.getNextFrame()).image;
          savedPixels = (await savedImage.toByteData())!;

          // 같은 시각을 편집 화면 painter로 직접 그림
          final ui.PictureRecorder recorder = ui.PictureRecorder();
          TrajectoryPainter(
            curve: flight.curve,
            style: tourStyle,
            readPosition: () => const Duration(seconds: 3),
            isFullPathVisible: false,
            repaint: Listenable.merge(const <Listenable>[]),
          ).paint(
            ui.Canvas(recorder),
            const ui.Size(tourWidthPixels * 1.0, tourHeightPixels * 1.0),
          );
          final ui.Image paintedImage = await recorder.endRecording().toImage(
            tourWidthPixels,
            tourHeightPixels,
          );
          paintedPixels = (await paintedImage.toByteData())!;
        });

        var opaquePixelCount = 0;
        for (var offset = 3; offset < savedPixels.lengthInBytes; offset += 4) {
          if (savedPixels.getUint8(offset) == 255) opaquePixelCount++;
        }
        expect(opaquePixelCount, greaterThan(0));

        var maximumChannelDifference = 0;
        for (var offset = 0; offset < savedPixels.lengthInBytes; offset++) {
          final int difference =
              (savedPixels.getUint8(offset) - paintedPixels.getUint8(offset))
                  .abs();
          if (difference > maximumChannelDifference) {
            maximumChannelDifference = difference;
          }
        }
        expect(maximumChannelDifference, lessThanOrEqualTo(1));

        // 출발점(0.45, 0.92)은 지면 페이드로 완전히 투명
        final int launchAlphaOffset =
            ((0.92 * tourHeightPixels).round() * tourWidthPixels +
                    (0.45 * tourWidthPixels).round()) *
                4 +
            3;
        expect(savedPixels.getUint8(launchAlphaOffset), 0);
      },
    },
  );
}
