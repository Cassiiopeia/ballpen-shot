import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_view.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import '../home/home_page_test_harness.dart';
import '../library/shot_test_factory.dart';
import 'analysis_queue_test_support.dart';

/// 여러 영상을 골랐다고 돌려주는 영상 고르기
class _FakeMultiplePicker extends SwingVideoPicker {
  const _FakeMultiplePicker(this.videoPaths);

  final List<String> videoPaths;

  @override
  Future<SwingVideoPickResult> pickAndOpen() async =>
      SwingVideoPickResult.multiple(videoPaths);

  @override
  Future<double?> readVideoAspectRatio(String videoFilePath) async => 9 / 16;
}

const List<String> _threeVideoPaths = <String>[
  '/cache/one.mp4',
  '/cache/two.mp4',
  '/cache/three.mp4',
];

/// 샷으로 저장하지 못하는 환경에서 영상 3개를 고름 (분석 현황 패널이 맡는 경우)
Future<void> _pickThreeVideos(
  WidgetTester tester,
  QueueFakeAutoTrackService service, {
  Size screenSize = const Size(375, 667),
  List<Shot> savedShots = const <Shot>[],
}) async {
  await pumpHomePage(
    tester,
    screenSize: screenSize,
    repository: CreateFailingShotRepository(
      initialIndex: ShotLibraryIndex(shots: savedShots),
    ),
    videoPicker: const _FakeMultiplePicker(_threeVideoPaths),
    extraOverrides: createQueueOverrides(service),
  );
  await tester.tap(find.text('영상 고르기'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('샷으로 저장하지 못한 영상들은 편집기로 가지 않고 분석 현황에 줄을 세움', (
    WidgetTester tester,
  ) async {
    final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    await _pickThreeVideos(tester, service);

    expect(find.text('분석 중 1/3'), findsOneWidget);
    expect(find.text('one.mp4'), findsOneWidget);
    expect(find.text('소리 분석 중 0%'), findsOneWidget);
    expect(find.text('대기 1'), findsOneWidget);
    expect(find.text('대기 2'), findsOneWidget);
    expect(service.analyzeCallCount, 1);
    expect(find.text('영상 고르기'), findsOneWidget);
    expect(tester.takeException(), isNull);

    service.report(0, AutoTrackStage.findingImpact, 0.42);
    await tester.pump();
    expect(find.text('임팩트 찾는 중 42%'), findsOneWidget);
    await service.drain(tester.pump);
  });

  testWidgets('끝난 영상은 결과 요약을 보이고 다음 영상이 이어서 분석됨', (WidgetTester tester) async {
    final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    await _pickThreeVideos(tester, service);

    service.complete(0, createTestResult(confirmedTimes: const <double>[1, 3]));
    await tester.pump();
    await tester.pump();
    expect(find.text('타구 2개 찾음'), findsOneWidget);
    expect(find.text('분석 중 2/3'), findsOneWidget);
    expect(find.text('대기 1'), findsOneWidget);

    service.fail(1, const AutoTrackFailedException('read failed'));
    await tester.pump();
    await tester.pump();
    service.complete(2, createTestResult());
    await tester.pump();
    await tester.pump();
    expect(find.text('실패'), findsOneWidget);
    expect(find.text('못 찾음'), findsOneWidget);
    expect(find.text('분석 끝 3개'), findsOneWidget);
    expect(find.text('모두 지우기'), findsOneWidget);

    await tester.tap(find.text('모두 지우기'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('one.mp4'), findsNothing);
    expect(find.text('분석 끝 3개'), findsNothing);
    await service.drain(tester.pump);
  });

  testWidgets('분석 취소와 대기 취소 버튼이 동작하고 다음 순번이 당겨짐', (WidgetTester tester) async {
    final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    await _pickThreeVideos(tester, service);

    await tester.tap(find.bySemanticsLabel('대기 취소').last);
    await tester.pump();
    expect(find.text('three.mp4'), findsNothing);
    expect(find.text('분석 중 1/2'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('분석 취소'));
    await tester.pump();
    await tester.pump();
    expect(find.text('one.mp4'), findsNothing);
    expect(find.text('two.mp4'), findsOneWidget);
    expect(find.text('대기 1'), findsNothing);
    expect(service.analyzeCallCount, 2);
    await service.drain(tester.pump);
  });

  testWidgets('보관함 화면에서도 머리 줄 아래에 현황이 보이고 아래 주 버튼 여백은 그대로', (
    WidgetTester tester,
  ) async {
    final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    const Size screenSize = Size(375, 667);
    await _pickThreeVideos(
      tester,
      service,
      screenSize: screenSize,
      savedShots: <Shot>[
        createTestShot(id: 'saved', createdAt: DateTime(2026, 12, 1, 12)),
      ],
    );

    expect(find.byType(ShotLibraryView), findsOneWidget);
    expect(find.text('분석 중 1/3'), findsOneWidget);
    expect(find.text('보관함'), findsOneWidget);
    final Rect buttonRect = tester.getRect(find.byType(BsPillButton).last);
    expect(buttonRect.bottom, screenSize.height - BsSpacing.screenEdge);
    expect(tester.takeException(), isNull);
    await service.drain(tester.pump);
  });
}
