import 'dart:ui' as ui;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// 측정 캔버스와 프레임 수 (기록 300프레임, 래스터 60프레임)
const Size _canvasSize = Size(400, 700);
const int _recordFrameCount = 300;
const int _rasterFrameCount = 60;
const Duration _flightDuration = Duration(milliseconds: 1800);

final TrajectoryCurve _curve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
  for (final (int pointIndex, Offset position) in const <Offset>[
    Offset(0.5, 0.9),
    Offset(0.42, 0.45),
    Offset(0.47, 0.22),
    Offset(0.6, 0.3),
    Offset(0.66, 0.42),
  ].indexed)
    TrajectoryPoint(
      time: _flightDuration * (pointIndex / 4),
      position: position,
    ),
]);

/// 프레임 번호 > 영상 시각 (비행 구간을 고르게 나눔)
Duration _frameTime(int frameIndex, int frameCount) =>
    _flightDuration * ((frameIndex + 1) / frameCount);

void main() {
  testWidgets('궤적 그리기 시간 측정 (프리셋별 기록·래스터)', (tester) async {
    final repaint = ValueNotifier<int>(0);
    for (final preset in trajectoryPresets) {
      var frameTime = Duration.zero;
      final painter = TrajectoryPainter(
        curve: _curve,
        style: preset.style,
        readPosition: () => frameTime,
        isFullPathVisible: false,
        repaint: repaint,
      );
      ui.Picture record(int frameIndex, int frameCount) {
        frameTime = _frameTime(frameIndex, frameCount);
        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), _canvasSize);
        return recorder.endRecording();
      }

      // 예열
      for (var frameIndex = 0; frameIndex < 30; frameIndex++) {
        record(frameIndex, 30).dispose();
      }
      final recordWatch = Stopwatch()..start();
      for (var frameIndex = 0; frameIndex < _recordFrameCount; frameIndex++) {
        record(frameIndex, _recordFrameCount).dispose();
      }
      recordWatch.stop();

      final pictures = <ui.Picture>[
        for (var frameIndex = 0; frameIndex < _rasterFrameCount; frameIndex++)
          record(frameIndex, _rasterFrameCount),
      ];
      final rasterWatch = Stopwatch();
      await tester.runAsync(() async {
        rasterWatch.start();
        for (final picture in pictures) {
          final image = await picture.toImage(
            _canvasSize.width.round(),
            _canvasSize.height.round(),
          );
          image.dispose();
        }
        rasterWatch.stop();
      });
      for (final picture in pictures) {
        picture.dispose();
      }
      final recordMicrosPerFrame =
          recordWatch.elapsedMicroseconds / _recordFrameCount;
      final rasterMicrosPerFrame =
          rasterWatch.elapsedMicroseconds / _rasterFrameCount;
      // ignore: avoid_print
      print(
        '[trajectory bench] ${preset.id.padRight(12)} '
        'record ${recordMicrosPerFrame.toStringAsFixed(1)} us/frame, '
        'raster ${rasterMicrosPerFrame.toStringAsFixed(0)} us/frame',
      );
    }
  });
}
