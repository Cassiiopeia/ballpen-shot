import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ballpen_shot/features/trajectory/domain/pen_color_palette.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_peak_color_paths.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_visible_path.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// 정점이 있는 포물선: 왼쪽 아래 > 꼭대기 > 오른쪽 아래
const Size _canvasSize = Size(390, 690);
const List<Offset> _apexPositions = <Offset>[
  Offset(0.10, 0.85),
  Offset(0.25, 0.45),
  Offset(0.45, 0.22),
  Offset(0.65, 0.30),
  Offset(0.85, 0.60),
  Offset(0.95, 0.85),
];

TrajectoryCurve _buildApexCurve() =>
    TrajectoryCurve.fromPoints(<TrajectoryPoint>[
      for (var index = 0; index < _apexPositions.length; index++)
        TrajectoryPoint(
          time: Duration(milliseconds: 300 * index),
          position: _apexPositions[index],
        ),
    ]);

TrajectoryStyle _duoStyle() => trajectoryPresets
    .firstWhere((TrajectoryPreset preset) => preset.id == 'broadcast_duo')
    .style
    // 지면 페이드는 색 판독을 가리므로 끔
    .copyWith(isGroundFadeEnabled: false);

void main() {
  test('프리셋 순서: tour 다음이 broadcast_duo(중계 2색)', () {
    expect(trajectoryPresets[0].id, 'tour');
    expect(trajectoryPresets[1].id, 'broadcast_duo');
    expect(trajectoryPresets[1].name, '중계 2색');
    final style = trajectoryPresets[1].style;
    expect(style.color, PenColorPalette.broadcastDuoBlue);
    expect(style.color.a, closeTo(0.9, 0.005));
    expect(style.peakColor, PenColorPalette.broadcastDuoRed);
    expect(style.glowLevel, TrajectoryEffectLevel.off);
    expect(style.shadowLevel, TrajectoryEffectLevel.off);
    expect(style.streakLevel, TrajectoryEffectLevel.off);
    expect(style.hasEdge, isFalse);
    expect(style.isGroundFadeEnabled, isTrue);
  });

  test('옛 저장본(peakColor 없음)은 2색 꺼짐, 저장 > 복원은 값 유지', () {
    final oldJson = trajectoryPresets.first.style.toJson()..remove('peakColor');
    expect(TrajectoryStyle.fromJson(oldJson).peakColor, isNull);
    expect(
      TrajectoryStyle.fromJson(<String, Object?>{
        'color': 0xFF112233,
      }).peakColor,
      isNull,
    );
    final style = _duoStyle();
    expect(TrajectoryStyle.fromJson(style.toJson()), style);
    expect(style.copyWith(peakColor: () => null).peakColor, isNull);
  });

  test('전환 지점은 상승 구간 정점 높이의 75%이고 앞뒤 경로가 같은 점을 공유', () {
    final visiblePath = TrajectoryVisiblePath()
      ..update(
        curve: _buildApexCurve(),
        size: _canvasSize,
        startProgress: 0,
        endProgress: 1,
      );
    final launchY = visiblePath.screenSamples.first.dy;
    final apexY = visiblePath.screenSamples
        .map((sample) => sample.dy)
        .reduce(math.min);
    final splitPoint = visiblePath.pointAtSampleIndex(
      visiblePath.peakColorSplitSampleIndex,
    );
    final heightRatio = (launchY - splitPoint.dy) / (launchY - apexY);
    expect(heightRatio, closeTo(0.75, 0.01));
    expect(
      visiblePath.peakColorSplitSampleIndex,
      lessThan(visiblePath.screenSamples.indexWhere((s) => s.dy == apexY)),
    );
    final splitPaths = TrajectoryPeakColorPaths.split(visiblePath);
    final beforeEnd = splitPaths.beforePath!.getBounds();
    final afterStart = splitPaths.afterPath!.getBounds();
    expect(beforeEnd.bottom, greaterThan(splitPoint.dy - 0.01));
    expect(afterStart.top, lessThan(splitPoint.dy));
  });

  testWidgets('중심선 색은 전환 지점에서 경로 길이 2% 이내로 파랑 > 빨강', (tester) async {
    final curve = _buildApexCurve();
    final style = _duoStyle();
    final recorder = ui.PictureRecorder();
    final repaint = ValueNotifier<int>(0);
    TrajectoryPainter(
      curve: curve,
      style: style,
      readPosition: () => curve.endTime,
      isFullPathVisible: true,
      repaint: repaint,
    ).paint(Canvas(recorder), _canvasSize);
    final visiblePath = TrajectoryVisiblePath()
      ..update(
        curve: curve,
        size: _canvasSize,
        startProgress: 0,
        endProgress: 1,
      );
    late final ByteData bytes;
    late final int imageWidth;
    await tester.runAsync(() async {
      final image = await recorder.endRecording().toImage(
        _canvasSize.width.toInt(),
        _canvasSize.height.toInt(),
      );
      imageWidth = image.width;
      bytes = (await image.toByteData())!;
      image.dispose();
    });
    final lengths = visiblePath.cumulativeLengthsPixels;
    final pathLength = lengths.last;
    var lastBlueLength = 0.0;
    var firstRedLength = pathLength;
    for (var length = 0.0; length <= pathLength; length += 0.5) {
      final point = visiblePath.pointAtLength(length);
      final offset = ((point.dy.round() * imageWidth) + point.dx.round()) * 4;
      final red = bytes.getUint8(offset);
      final blue = bytes.getUint8(offset + 2);
      if (blue > red + 60) lastBlueLength = math.max(lastBlueLength, length);
      if (red > blue + 60 &&
          length < firstRedLength &&
          length > lastBlueLength - 1) {
        firstRedLength = length;
      }
    }
    final transitionRatio = (firstRedLength - lastBlueLength) / pathLength;
    expect(transitionRatio.abs(), lessThan(0.005));
    final splitLength = visiblePath.lengthPixelsAt(
      visiblePath.peakColorSplitSampleIndex,
    );
    expect((lastBlueLength - splitLength).abs() / pathLength, lessThan(0.02));
  });
}
