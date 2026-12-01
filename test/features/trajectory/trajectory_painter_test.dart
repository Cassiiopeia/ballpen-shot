import 'dart:ui' as ui;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_preset_thumbnail.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const Size videoSize = Size(390, 690);

TrajectoryCurve buildCurve(List<Offset> positions) =>
    TrajectoryCurve.fromPoints([
      for (var index = 0; index < positions.length; index++)
        TrajectoryPoint(
          time: Duration(milliseconds: 500 + 300 * index),
          position: positions[index],
        ),
    ]);

/// 한 프레임 그리기 > 기록된 Picture
ui.Picture paintFrame(TrajectoryPainter painter, {Size size = videoSize}) {
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  return recorder.endRecording();
}

/// 기록된 Picture > 래스터 결과에 보이는 픽셀이 있는지
Future<bool> hasVisiblePixels(ui.Picture picture, Size size) async {
  final image = await picture.toImage(size.width.ceil(), size.height.ceil());
  final byteData = await image.toByteData();
  image.dispose();
  final bytes = byteData!.buffer.asUint8List();
  for (var alphaOffset = 3; alphaOffset < bytes.length; alphaOffset += 4) {
    if (bytes[alphaOffset] > 0) {
      return true;
    }
  }
  return false;
}

void main() {
  final curve = buildCurve(const [
    Offset(0.1, 0.8),
    Offset(0.35, 0.4),
    Offset(0.6, 0.25),
    Offset(0.9, 0.7),
  ]);
  final repaint = ValueNotifier<int>(0);

  // 프리셋 8종에 옵션 조합을 더한 스타일 목록
  final styles = <TrajectoryStyle>[
    for (final preset in trajectoryPresets) preset.style,
    for (final preset in trajectoryPresets)
      preset.style.copyWith(
        tail: TrajectoryTail.short,
        lineEnd: TrajectoryLineEnd.tapered,
        glowLevel: TrajectoryEffectLevel.strong,
        shadowLevel: TrajectoryEffectLevel.strong,
        isFadeOutEnabled: true,
        hasBallMarker: true,
      ),
  ];

  // 시작 전, 시작, 구간 중간, 끝, 페이드 아웃 중, 페이드 아웃 이후
  const frameTimes = <Duration>[
    Duration.zero,
    Duration(milliseconds: 500),
    Duration(milliseconds: 517),
    Duration(milliseconds: 933),
    Duration(milliseconds: 1400),
    Duration(milliseconds: 1800),
    Duration(milliseconds: 2500),
  ];

  testWidgets('프리셋 8종 미리보기 그림이 예외 없이 그려짐', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(
          children: [
            for (final preset in trajectoryPresets)
              SizedBox(
                width: 64,
                height: 44,
                child: TrajectoryPresetThumbnail(style: preset.style),
              ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(TrajectoryPresetThumbnail), findsNWidgets(8));
    expect(
      tester.getSize(find.byType(TrajectoryPresetThumbnail).first),
      const Size(64, 44),
    );
  });

  testWidgets('미리보기는 모든 프리셋에서 실제 픽셀을 남김', (tester) async {
    const thumbnailSize = Size(64, 44);
    for (final preset in trajectoryPresets) {
      final picture = paintFrame(
        TrajectoryPainter.preview(style: preset.style),
        size: thumbnailSize,
      );
      final isVisible = await tester.runAsync(
        () => hasVisiblePixels(picture, thumbnailSize),
      );
      expect(isVisible, isTrue, reason: preset.id);
    }
  });

  testWidgets('CustomPaint에서 시각이 바뀌어도 예외 없이 다시 그려짐', (tester) async {
    var position = Duration.zero;
    for (final style in styles) {
      await tester.pumpWidget(
        Center(
          child: SizedBox.fromSize(
            size: videoSize,
            child: CustomPaint(
              painter: TrajectoryPainter(
                curve: curve,
                style: style,
                readPosition: () => position,
                isFullPathVisible: false,
                repaint: repaint,
              ),
            ),
          ),
        ),
      );
      for (final frameTime in frameTimes) {
        position = frameTime;
        repaint.value++;
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('모든 스타일과 시각의 프레임이 래스터까지 예외 없이 처리됨', (tester) async {
    for (final style in styles) {
      for (final isFullPathVisible in [false, true]) {
        for (final frameTime in frameTimes) {
          final picture = paintFrame(
            TrajectoryPainter(
              curve: curve,
              style: style,
              readPosition: () => frameTime,
              isFullPathVisible: isFullPathVisible,
              repaint: repaint,
            ),
          );
          final isVisible = await tester.runAsync(
            () => hasVisiblePixels(picture, videoSize),
          );
          final isBeforeStart = frameTime < curve.startTime;
          final isFadedOut =
              style.isFadeOutEnabled &&
              frameTime >= curve.endTime + const Duration(milliseconds: 800);
          expect(
            isVisible,
            isFullPathVisible || !(isBeforeStart || isFadedOut),
            reason: '$frameTime full=$isFullPathVisible',
          );
        }
      }
    }
  });

  test('점 0개, 1개, 2개, 중복 위치 곡선도 예외 없이 그려짐', () {
    final curves = <TrajectoryCurve>[
      TrajectoryCurve.empty,
      buildCurve(const [Offset(0.5, 0.5)]),
      buildCurve(const [Offset(0.2, 0.8), Offset(0.8, 0.3)]),
      buildCurve(const [Offset(0.4, 0.4), Offset(0.4, 0.4), Offset(0.4, 0.4)]),
    ];
    for (final edgeCurve in curves) {
      for (final style in styles) {
        for (final frameTime in frameTimes) {
          final painter = TrajectoryPainter(
            curve: edgeCurve,
            style: style,
            readPosition: () => frameTime,
            isFullPathVisible: false,
            repaint: repaint,
          );
          expect(() => paintFrame(painter), returnsNormally);
          expect(() => paintFrame(painter, size: Size.zero), returnsNormally);
        }
      }
    }
  });

  test('shouldRepaint는 curve, style, isFullPathVisible만 비교', () {
    TrajectoryPainter buildPainter({
      TrajectoryCurve? painterCurve,
      TrajectoryStyle style = TrajectoryStyle.fallback,
      bool isFullPathVisible = false,
    }) => TrajectoryPainter(
      curve: painterCurve ?? curve,
      style: style,
      readPosition: () => Duration.zero,
      isFullPathVisible: isFullPathVisible,
      repaint: repaint,
    );

    final basePainter = buildPainter();
    expect(buildPainter().shouldRepaint(basePainter), isFalse);
    expect(
      buildPainter(
        painterCurve: buildCurve(const [Offset(0.1, 0.1)]),
      ).shouldRepaint(basePainter),
      isTrue,
    );
    expect(
      buildPainter(
        style: trajectoryPresets.first.style,
      ).shouldRepaint(basePainter),
      isTrue,
    );
    expect(
      buildPainter(isFullPathVisible: true).shouldRepaint(basePainter),
      isTrue,
    );
  });
}
