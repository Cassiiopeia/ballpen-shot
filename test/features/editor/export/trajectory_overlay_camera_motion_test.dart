import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/presentation/export/trajectory_overlay_rasterizer.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import '../../../support/table_test_runner.dart';
import '../../trajectory/camera_motion_test_factory.dart';

const int _widthPixels = 240;
const int _heightPixels = 240;
const Duration _sampleTime = Duration(seconds: 1);

/// 1초에 먼 배경이 오른쪽으로 0.1 움직인 카메라 + 위쪽(먼 배경 층) 타구 (#135)
final BallFlight _movingCameraFlight = BallFlight(
  points: const <TrajectoryPoint>[
    TrajectoryPoint(time: Duration.zero, position: ui.Offset(0.2, 0.4)),
    TrajectoryPoint(
      time: Duration(milliseconds: 400),
      position: ui.Offset(0.3, 0.15),
    ),
    TrajectoryPoint(
      time: Duration(milliseconds: 800),
      position: ui.Offset(0.45, 0.3),
    ),
  ],
  cameraMotion: createShiftTrack(),
);

/// 편집 화면 painter로 sampleTime 모습 그리기 > RGBA 바이트
Future<ByteData> _paintEditorPixels(BallFlight flight) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  TrajectoryPainter(
    curve: flight.curve,
    cameraMotion: flight.cameraMotion,
    style: TrajectoryStyle.fallback,
    readPosition: () => _sampleTime,
    isFullPathVisible: false,
    repaint: Listenable.merge(const <Listenable>[]),
  ).paint(
    ui.Canvas(recorder),
    const ui.Size(_widthPixels * 1.0, _heightPixels * 1.0),
  );
  final ui.Image image = await recorder.endRecording().toImage(
    _widthPixels,
    _heightPixels,
  );
  return (await image.toByteData())!;
}

/// 내보내기 래스터라이저로 sampleTime 겹침 그림 저장 > 다시 읽은 RGBA 바이트
Future<ByteData> _rasterizeExportPixels(BallFlight flight) async {
  final Directory workDirectory = Directory.systemTemp.createTempSync(
    'overlay_camera_motion',
  );
  try {
    final File frameFile = File('${workDirectory.path}/frame.png');
    await TrajectoryOverlayRasterizer(
      flights: <BallFlight>[flight],
      style: TrajectoryStyle.fallback,
      isFullPathVisible: false,
    ).rasterizeToFile(
      sampleTime: _sampleTime,
      widthPixels: _widthPixels,
      heightPixels: _heightPixels,
      isMirrored: false,
      filePath: frameFile.path,
    );
    final ui.Codec codec = await ui.instantiateImageCodec(
      frameFile.readAsBytesSync(),
    );
    return (await (await codec.getNextFrame()).image.toByteData())!;
  } finally {
    // 임시 폴더 정리 (성공·실패 공통)
    workDirectory.deleteSync(recursive: true);
  }
}

/// 두 그림의 채널별 최대 차이
int _maximumChannelDifference(ByteData first, ByteData second) {
  var maximumDifference = 0;
  for (var offset = 0; offset < first.lengthInBytes; offset++) {
    final int difference = (first.getUint8(offset) - second.getUint8(offset))
        .abs();
    if (difference > maximumDifference) maximumDifference = difference;
  }
  return maximumDifference;
}

/// 투명하지 않은 픽셀의 평균 x (px)
double _meanDrawnX(ByteData pixels) {
  var drawnCount = 0;
  var sumX = 0.0;
  for (var index = 0; index < _widthPixels * _heightPixels; index++) {
    if (pixels.getUint8(index * 4 + 3) == 0) continue;
    drawnCount++;
    sumX += index % _widthPixels;
  }
  expect(drawnCount, greaterThan(0));
  return sumX / drawnCount;
}

void main() {
  testRows(
    '카메라 움직임 겹침 그림 표: 내보내기 = 편집 화면, 장면 따라 이동',
    <String, Future<void> Function()>{
      '내보내기 겹침 그림이 같은 시각 편집 화면 그림과 같음': () async {
        late ByteData exportedPixels;
        late ByteData editorPixels;
        await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
          exportedPixels = await _rasterizeExportPixels(_movingCameraFlight);
          editorPixels = await _paintEditorPixels(_movingCameraFlight);
        });
        expect(
          _maximumChannelDifference(exportedPixels, editorPixels),
          lessThanOrEqualTo(1),
        );
      },
      '카메라가 움직인 시각에는 선도 먼 배경 이동(+0.1 = 24px)만큼 옮겨 그림': () async {
        late ByteData movedPixels;
        late ByteData screenFixedPixels;
        await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
          movedPixels = await _rasterizeExportPixels(_movingCameraFlight);
          screenFixedPixels = await _rasterizeExportPixels(
            BallFlight(points: _movingCameraFlight.points),
          );
        });
        expect(
          _meanDrawnX(movedPixels) - _meanDrawnX(screenFixedPixels),
          closeTo(0.1 * _widthPixels, 2),
        );
      },
    },
  );
}
