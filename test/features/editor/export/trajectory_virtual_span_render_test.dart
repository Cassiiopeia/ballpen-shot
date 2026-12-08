import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/presentation/export/trajectory_overlay_rasterizer.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import '../../../support/table_test_runner.dart';

// 세로 화면 (#177 시야 밖 잇기 시험)
const int _portraitWidthPixels = 100;
const int _portraitHeightPixels = 200;
const ui.Color _redLine = ui.Color.from(alpha: 1, red: 1, green: 0, blue: 0);

/// 상승(0~0.2초, 관측) > 화면 위 밖 꼭대기(가상, t=0.8초 y=-0.6) > 하강(1.4~1.6초, 관측). 가상 구간 0.2~1.4초
BallFlight _createBridgedFlight({Duration? visibleUntil}) {
  return BallFlight(
    impactTime: Duration.zero,
    isObservedTrack: true,
    points: <TrajectoryPoint>[
      for (int step = 0; step <= 16; step++)
        TrajectoryPoint(
          time: Duration(milliseconds: step * 100),
          // x 는 오른쪽으로 고르게, y 는 꼭대기 기준 2차 (화면 위 밖까지 올라감)
          position: ui.Offset(
            0.3 + 0.02 * step,
            -0.6 + 2.34 * (step / 10 - 0.8) * (step / 10 - 0.8),
          ),
        ),
    ],
    virtualSpans: const <TrajectoryVirtualSpan>[
      TrajectoryVirtualSpan(
        start: Duration(milliseconds: 200),
        end: Duration(milliseconds: 1400),
      ),
    ],
    visibleUntil: visibleUntil,
  );
}

/// 같은 painter로 세로 화면 위에 화면 높이만큼 여백을 둔 큰 그림을 그림 (화면 밖으로 번지는지 확인용)
Future<ByteData> _paintWithMarginAbove(BallFlight flight, Duration time) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final ui.Canvas canvas = ui.Canvas(recorder)
    ..translate(0, _portraitHeightPixels.toDouble());
  TrajectoryPainter(
    curve: flight.curve,
    style: const TrajectoryStyle(color: _redLine),
    readPosition: () => time,
    isFullPathVisible: false,
    visibleUntil: flight.visibleUntil,
    repaint: Listenable.merge(const <Listenable>[]),
  ).paint(
    canvas,
    ui.Size(_portraitWidthPixels * 1.0, _portraitHeightPixels * 1.0),
  );
  final ui.Image image = await recorder.endRecording().toImage(
    _portraitWidthPixels,
    _portraitHeightPixels * 2,
  );
  return (await image.toByteData())!;
}

/// 행 범위 [firstRow, lastRow) 안 가장 큰 불투명도
int _maximumAlphaInRows(ByteData pixels, int width, int firstRow, int lastRow) {
  var maximumAlpha = 0;
  for (var row = firstRow; row < lastRow; row++) {
    for (var column = 0; column < width; column++) {
      final int alpha = pixels.getUint8((row * width + column) * 4 + 3);
      if (alpha > maximumAlpha) maximumAlpha = alpha;
    }
  }
  return maximumAlpha;
}

void main() {
  late Directory workDirectory;

  void resetWorkDirectory() {
    final Directory created = Directory.systemTemp.createTempSync(
      'virtual_span_render',
    );
    workDirectory = created;
    addTearDown(() => created.deleteSync(recursive: true));
  }

  testRows(
    '시야 밖 잇기 그리기 표 (#177): 화면·영상 저장 공통',
    <String, Future<void> Function()>{
      '시야 밖 잇기(#177): 가상 구간도 관측과 같게(#326), 꼭대기는 화면 위에서 잘림, 착지 흰 원': () async {
        resetWorkDirectory();
        late ByteData saved;
        late ByteData withMargin;
        await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
          final File frameFile = File('${workDirectory.path}/bridged.png');
          await TrajectoryOverlayRasterizer(
            flights: <BallFlight>[_createBridgedFlight()],
            style: const TrajectoryStyle(color: _redLine),
            isFullPathVisible: false,
          ).rasterizeToFile(
            sampleTime: const Duration(seconds: 2),
            widthPixels: _portraitWidthPixels,
            heightPixels: _portraitHeightPixels,
            isMirrored: false,
            filePath: frameFile.path,
          );
          final ui.Codec codec = await ui.instantiateImageCodec(
            frameFile.readAsBytesSync(),
          );
          saved = (await (await codec.getNextFrame()).image.toByteData())!;
          withMargin = await _paintWithMarginAbove(
            _createBridgedFlight(),
            const Duration(seconds: 2),
          );
        });
        // 화면 위 여백(가상 꼭대기 자리)은 비어 있음, 화면 맨 윗줄까지는 옅은 선이 닿음
        expect(
          _maximumAlphaInRows(
            withMargin,
            _portraitWidthPixels,
            0,
            _portraitHeightPixels,
          ),
          0,
        );
        final int topEdgeAlpha = _maximumAlphaInRows(
          saved,
          _portraitWidthPixels,
          0,
          2,
        );
        expect(topEdgeAlpha, greaterThan(0));
        // 가상 구간(화면 위쪽)도 관측 상승(화면 아래쪽)과 같은 진하기 (#326)
        final int observedAlpha = _maximumAlphaInRows(
          saved,
          _portraitWidthPixels,
          (0.4 * _portraitHeightPixels).round(),
          (0.6 * _portraitHeightPixels).round(),
        );
        final int virtualAlpha = _maximumAlphaInRows(
          saved,
          _portraitWidthPixels,
          (0.12 * _portraitHeightPixels).round(),
          (0.22 * _portraitHeightPixels).round(),
        );
        expect(virtualAlpha, greaterThanOrEqualTo(observedAlpha * 0.9));
        // 착지(마지막 점) 자리에 흰 화소
        final ui.Offset landing = _createBridgedFlight().points.last.position;
        var whitePixelCount = 0;
        for (var row = 0; row < _portraitHeightPixels; row++) {
          for (var column = 0; column < _portraitWidthPixels; column++) {
            final int offset = (row * _portraitWidthPixels + column) * 4;
            final bool isNearLanding =
                (column - landing.dx * _portraitWidthPixels).abs() < 8 &&
                (row - landing.dy * _portraitHeightPixels).abs() < 8;
            if (isNearLanding &&
                saved.getUint8(offset) > 200 &&
                saved.getUint8(offset + 1) > 200 &&
                saved.getUint8(offset + 2) > 200) {
              whitePixelCount++;
            }
          }
        }
        expect(whitePixelCount, greaterThan(0));
      },
      '장면 컷(숨김 시각) 뒤에는 선·임팩트 점을 그리지 않음 (#177)': () async {
        resetWorkDirectory();
        late ByteData beforeCut;
        late ByteData afterCut;
        await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
          final BallFlight flight = _createBridgedFlight(
            visibleUntil: const Duration(seconds: 1),
          );
          beforeCut = await _paintWithMarginAbove(
            flight,
            const Duration(milliseconds: 900),
          );
          afterCut = await _paintWithMarginAbove(
            flight,
            const Duration(milliseconds: 1000),
          );
        });
        expect(
          _maximumAlphaInRows(
            beforeCut,
            _portraitWidthPixels,
            _portraitHeightPixels,
            _portraitHeightPixels * 2,
          ),
          greaterThan(0),
        );
        expect(
          _maximumAlphaInRows(
            afterCut,
            _portraitWidthPixels,
            0,
            _portraitHeightPixels * 2,
          ),
          0,
        );
      },
    },
  );
}
