import 'dart:io';
import 'dart:ui' as ui;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// 실행: flutter test tool/line_detail/render_line_detail_gallery_test.dart
//        --dart-define=OUTPUT_DIR=<폴더> [--dart-define=FILE_PREFIX=<접두사>]
//        [--dart-define=FRAME_PROGRESSES=0.3,0.6,1.0]
const String _outputDirectoryPath = String.fromEnvironment(
  'OUTPUT_DIR',
  defaultValue: 'docs/projectops/launch/line_detail',
);
const String _filePrefix = String.fromEnvironment(
  'FILE_PREFIX',
  defaultValue: 'after',
);

// 한 칸 크기(논리 픽셀), 배율, 그리는 시점(진행률)
const Size _cellSize = Size(300, 525);
const double _pixelRatio = 2;
const String _frameProgressList = String.fromEnvironment(
  'FRAME_PROGRESSES',
  defaultValue: '0.3,0.6,1.0',
);
final List<double> _frameProgresses = <double>[
  for (final String progress in _frameProgressList.split(','))
    double.parse(progress),
];
const Duration _flightDuration = Duration(milliseconds: 2100);

// 하늘·잔디 배경 색
const Color _skyTop = Color(0xFF4F97DC);
const Color _skyHorizon = Color(0xFFD5E9F6);
const Color _grassFar = Color(0xFF5C9A45);
const Color _grassNear = Color(0xFF2E6A2B);
const double _horizonRatio = 0.62;

// 뒤에서 찍은 샷: 빠르게 솟았다가 멀어지며 느려짐 (정규화 좌표, 시각 ms)
const List<(int, Offset)> _shotPoints = <(int, Offset)>[
  (0, Offset(0.5, 0.9)),
  (250, Offset(0.44, 0.5)),
  (800, Offset(0.45, 0.25)),
  (1500, Offset(0.55, 0.24)),
  (2100, Offset(0.62, 0.36)),
];

final TrajectoryCurve _curve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
  for (final (int milliseconds, Offset position) in _shotPoints)
    TrajectoryPoint(
      time: Duration(milliseconds: milliseconds),
      position: position,
    ),
]);

void _paintBackground(Canvas canvas) {
  final horizonY = _cellSize.height * _horizonRatio;
  final skyRect = Rect.fromLTWH(0, 0, _cellSize.width, horizonY);
  final grassRect = Rect.fromLTRB(
    0,
    horizonY,
    _cellSize.width,
    _cellSize.height,
  );
  canvas
    ..drawRect(
      skyRect,
      Paint()
        ..shader = ui.Gradient.linear(
          skyRect.topCenter,
          skyRect.bottomCenter,
          <Color>[_skyTop, _skyHorizon],
        ),
    )
    ..drawRect(
      grassRect,
      Paint()
        ..shader = ui.Gradient.linear(
          grassRect.topCenter,
          grassRect.bottomCenter,
          <Color>[_grassFar, _grassNear],
        ),
    );
}

// 프리셋 미리보기 칸: 크기(논리 픽셀), 배율, 어두운 바탕
const Size _thumbnailSize = Size(72, 44);
const double _thumbnailPixelRatio = 4;
const double _thumbnailGap = 6;
const Color _thumbnailBackground = Color(0xFF101114);

void main() {
  testWidgets('프리셋 미리보기 그림을 한 줄로 저장', (tester) async {
    Directory(_outputDirectoryPath).createSync(recursive: true);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_thumbnailPixelRatio);
    final cellWidth = _thumbnailSize.width + _thumbnailGap;
    for (final (int presetIndex, TrajectoryPreset preset)
        in trajectoryPresets.indexed) {
      canvas
        ..save()
        ..translate(cellWidth * presetIndex, 0)
        ..clipRect(Offset.zero & _thumbnailSize)
        ..drawRect(
          Offset.zero & _thumbnailSize,
          Paint()..color = _thumbnailBackground,
        );
      TrajectoryPainter.preview(
        style: preset.style,
      ).paint(canvas, _thumbnailSize);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    await tester.runAsync(() async {
      final image = await picture.toImage(
        (cellWidth * trajectoryPresets.length * _thumbnailPixelRatio).round(),
        (_thumbnailSize.height * _thumbnailPixelRatio).round(),
      );
      final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$_outputDirectoryPath/${_filePrefix}_thumbnails.png',
      ).writeAsBytesSync(pngBytes!.buffer.asUint8List());
      image.dispose();
    });
    picture.dispose();
  });

  testWidgets('프리셋별 세 시점 그림을 PNG로 저장', (tester) async {
    final repaint = ValueNotifier<int>(0);
    Directory(_outputDirectoryPath).createSync(recursive: true);
    for (final preset in trajectoryPresets) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(_pixelRatio);
      for (final (int cellIndex, double progress) in _frameProgresses.indexed) {
        canvas
          ..save()
          ..translate(_cellSize.width * cellIndex, 0)
          ..clipRect(Offset.zero & _cellSize);
        _paintBackground(canvas);
        TrajectoryPainter(
          curve: _curve,
          style: preset.style,
          readPosition: () => _flightDuration * progress,
          isFullPathVisible: false,
          repaint: repaint,
        ).paint(canvas, _cellSize);
        canvas.restore();
      }
      final picture = recorder.endRecording();
      await tester.runAsync(() async {
        final image = await picture.toImage(
          (_cellSize.width * _frameProgresses.length * _pixelRatio).round(),
          (_cellSize.height * _pixelRatio).round(),
        );
        final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);
        File(
          '$_outputDirectoryPath/${_filePrefix}_${preset.id}.png',
        ).writeAsBytesSync(pngBytes!.buffer.asUint8List());
        image.dispose();
      });
      picture.dispose();
    }
  });
}
