import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_plan.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';

import 'video_export_test_support.dart';

VideoExportPlan _planFor(VideoExportOptions options) => VideoExportPlan.build(
  flights: [createTestFlight()],
  style: TrajectoryStyle.fallback.copyWith(isFadeOutEnabled: true),
  isFullPathVisible: options.isFullPathVisible,
  videoDuration: const Duration(seconds: 4),
  videoFramesPerSecond: 30,
  fadeOutDuration: TrajectoryFadeOut.duration,
  playbackSpeedFactor: options.playbackSpeed.factor,
);

int _estimate(VideoExportOptions options, int shortSide) =>
    VideoExportSizeEstimator.estimateBytes(
      sourceBytes: 1000,
      sourceShortSidePixels: shortSide,
      options: options,
    );

void main() {
  test('옵션 > 계획: 0.5배면 보이는 구간은 2배로, 그림 시각은 원본 시각 그대로', () {
    final VideoExportPlan normal = _planFor(const VideoExportOptions());
    final VideoExportPlan half = _planFor(
      const VideoExportOptions(playbackSpeed: ExportPlaybackSpeed.half),
    );

    expect(half.slots.length, normal.slots.length);
    expect(half.slots.first.startTime, normal.slots.first.startTime * 2);
    expect(half.slots.last.endTime, normal.slots.last.endTime * 2);
    expect(half.slots.first.sampleTime, normal.slots.first.sampleTime);
  });

  test('옵션 > 계획: 전체 표시는 한 장', () {
    final VideoExportPlan plan = _planFor(
      const VideoExportOptions(
        trajectoryDisplay: ExportTrajectoryDisplay.showFullPath,
      ),
    );

    expect(plan.slots, hasLength(1));
  });

  test('예상 파일 크기: 면적 비율과 배속 반영, 원본보다 작은 목표는 키우지 않음', () {
    const VideoExportOptions p1080 = VideoExportOptions(
      resolution: ExportResolution.p1080,
    );
    expect(_estimate(const VideoExportOptions(), 2160), 1000);
    expect(_estimate(p1080, 2160), 250);
    expect(_estimate(p1080, 720), 1000);
    expect(
      _estimate(
        const VideoExportOptions(playbackSpeed: ExportPlaybackSpeed.half),
        1080,
      ),
      2000,
    );
  });

  test('옵션 요약 줄은 선택을 그대로 나열', () {
    final String summary = EditorExportTexts.describeOptions(
      const VideoExportOptions(
        resolution: ExportResolution.p720,
        isTrajectoryIncluded: false,
      ),
      1024 * 1024 * 100,
      1080,
    );

    expect(summary, contains('720p'));
    expect(summary, contains('원본 영상'));
    expect(summary, isNot(contains('재생에 맞춰')));
    expect(summary, contains('약 '));
  });

  testWidgets('옵션 시트: 칩을 고르면 요약 줄이 바뀜 (캡처를 /tmp에 저장)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final GlobalKey captureKey = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildBsTheme(),
          home: Scaffold(
            body: RepaintBoundary(
              key: captureKey,
              child: Container(
                color: const Color(0xff070b08),
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.all(16),
                child: EditorExportSheet(
                  sourceVideoBytes: 50 * 1024 * 1024,
                  sourceShortSidePixels: 1080,
                  onSavePressed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _capture(tester, captureKey, '/tmp/export_options_before.png');
    expect(find.textContaining('원본 · 궤적 입힌 영상'), findsOneWidget);

    await tester.tap(find.text('720p'));
    await tester.tap(find.text('0.5배'));
    await tester.tap(find.text(BsLabels.share));
    await tester.pump();

    expect(find.textContaining('720p · 궤적 입힌 영상'), findsOneWidget);
    expect(find.textContaining('0.5배 · 공유'), findsOneWidget);
    await _capture(tester, captureKey, '/tmp/export_options_after.png');

    await tester.tap(find.text('원본 영상'));
    await tester.pump();
    expect(find.text('궤적 표시'), findsNothing);
  });
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String path) async {
  await tester.runAsync(() async {
    final RenderRepaintBoundary boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage();
    final ByteData bytes = (await image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!;
    File(path).writeAsBytesSync(bytes.buffer.asUint8List());
  });
}
