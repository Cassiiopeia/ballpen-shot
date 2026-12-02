import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import '../auto_track/synthetic_swing_source.dart';
import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

List<Override> _createOverrides(FakeAutoTrackService service) => <Override>[
  appPreferenceStoreProvider.overrideWithValue(MemoryAppPreferenceStore()),
  isAutoTrackSupportedProvider.overrideWithValue(true),
  autoTrackServiceProvider.overrideWithValue(service),
  swingSourcesFactoryProvider.overrideWithValue((String videoPath) {
    final SyntheticSwingSource source = SyntheticSwingSource(
      const SyntheticSwingScene(),
    );
    return (
      frameSource: source as SwingFrameSource,
      audioSource: source as SwingAudioSource,
    );
  }),
];

/// 편집 화면을 띄우고 분석을 시작한 상태까지
Future<(FakeAutoTrackService, FakeEditorPlayback)> _pumpAnalyzingEditor(
  WidgetTester tester, {
  Size screenSize = const Size(375, 667),
}) async {
  final FakeAutoTrackService service = FakeAutoTrackService();
  final FakeEditorPlayback playback = await pumpEditorLayout(
    tester,
    screenSize: screenSize,
    overrides: _createOverrides(service),
  );
  readEditorContainer(
    tester,
  ).read(autoTrackProvider.notifier).start('video.mp4');
  await tester.pump();
  return (service, playback);
}

void main() {
  for (final Size screenSize in const <Size>[Size(375, 667), Size(390, 844)]) {
    testWidgets(
      '${screenSize.width.round()}x${screenSize.height.round()}: 분석 중 단계·진행률 표시, 넘침 없음',
      (WidgetTester tester) async {
        final (FakeAutoTrackService service, _) = await _pumpAnalyzingEditor(
          tester,
          screenSize: screenSize,
        );
        expect(find.text('소리 분석 중'), findsOneWidget);
        service.report(AutoTrackStage.findingImpact, 0.42);
        await tester.pumpAndSettle();
        expect(find.text('임팩트 찾는 중'), findsOneWidget);
        expect(find.text('42%'), findsOneWidget);
        service.report(AutoTrackStage.buildingTrajectory, 0.9);
        await tester.pumpAndSettle();
        expect(find.text('궤적 계산 중'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // 알약이 화면 안에 있고 도구 줄과 겹치지 않음
        final Rect pillRect = tester.getRect(find.byType(BsStatusPill));
        expect(pillRect.left, greaterThanOrEqualTo(0));
        expect(pillRect.right, lessThanOrEqualTo(screenSize.width - 60));
      },
    );
  }

  testWidgets('분석 중에도 점을 찍을 수 있고, 취소하면 알약이 바로 사라짐', (
    WidgetTester tester,
  ) async {
    final (FakeAutoTrackService service, _) = await _pumpAnalyzingEditor(
      tester,
    );
    await tester.tapAt(findViewportPosition(tester, const Offset(0.4, 0.3)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(1));

    await tester.tap(find.bySemanticsLabel('분석 취소'));
    await tester.pumpAndSettle();
    expect(find.byType(BsStatusPill), findsNothing);
    expect(service.lastRun!.isCancelled, isTrue);
  });

  testWidgets('확인된 타구는 한 번에 모두 적용, 되돌리기 한 번으로 취소', (WidgetTester tester) async {
    final (FakeAutoTrackService service, FakeEditorPlayback playback) =
        await _pumpAnalyzingEditor(tester);
    service.complete(createTestResult(confirmedTimes: const <double>[1, 3]));
    await tester.pumpAndSettle();

    EditorState state = readEditorState(tester);
    expect(state.flights, hasLength(2));
    // 자동 적용은 타구를 선택하지 않음 (손잡이 없음, 선을 눌러 고름)
    expect(state.selectedFlightIndex, isNull);
    expect(playback.position.value, const Duration(seconds: 1));
    expect(find.text('타구 2개를 찾았어요'), findsOneWidget);
    expect(tester.takeException(), isNull);

    readEditorContainer(tester).read(editorProvider.notifier).undo();
    await tester.pump();
    state = readEditorState(tester);
    expect(state.flights, isEmpty);
    expect(state.canUndo, isFalse);

    await tester.pump(AutoTrackNotifier.noticeDuration);
    await tester.pumpAndSettle();
    expect(find.byType(BsStatusPill), findsNothing);
  });

  testWidgets('처음 자동 결과가 적용될 때 선 누르기 안내를 한 번만 보여 줌', (
    WidgetTester tester,
  ) async {
    final (FakeAutoTrackService service, _) = await _pumpAnalyzingEditor(
      tester,
    );
    service.complete(createTestResult(confirmedTimes: const <double>[1, 3]));
    await tester.pumpAndSettle();
    expect(find.text('선을 눌러 고르고 지울 수 있어요'), findsOneWidget);
    expect(readEditorState(tester).selectedFlightIndex, isNull);

    await tester.pump(EditorNoticeNotifier.noticeDuration);
    await tester.pumpAndSettle();
    expect(find.text('선을 눌러 고르고 지울 수 있어요'), findsNothing);

    // 같은 저장소로 다시 적용해도 안내는 다시 뜨지 않음
    final EditorNotifier editorNotifier = readEditorContainer(
      tester,
    ).read(editorProvider.notifier);
    editorNotifier.undo();
    readEditorContainer(
      tester,
    ).read(editorNoticeProvider.notifier).showFlightTapHintOnce();
    await tester.pumpAndSettle();
    expect(find.text('선을 눌러 고르고 지울 수 있어요'), findsNothing);
  });

  testWidgets('이미 점을 찍었으면 덮어쓰지 않고 적용 알약으로 물어봄', (WidgetTester tester) async {
    final (FakeAutoTrackService service, _) = await _pumpAnalyzingEditor(
      tester,
    );
    await tester.tapAt(findViewportPosition(tester, const Offset(0.4, 0.3)));
    await tester.pumpAndSettle();
    service.complete(createTestResult(confirmedTimes: const <double>[1, 3]));
    await tester.pumpAndSettle();

    expect(readEditorState(tester).flights, hasLength(1));
    expect(find.text('자동 궤적 적용'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('자동 궤적 적용'));
    await tester.pumpAndSettle();
    final EditorState state = readEditorState(tester);
    expect(state.flights, hasLength(3));
    // 직접 찍은 점은 그대로
    expect(
      state.flights.where((flight) => flight.impactTime == null).single.points,
      hasLength(1),
    );
    await tester.pump(AutoTrackNotifier.noticeDuration);
  });

  testWidgets('후보는 스크러버 눈금으로 두고, 눌러서 궤적 만들기', (WidgetTester tester) async {
    final (FakeAutoTrackService service, FakeEditorPlayback playback) =
        await _pumpAnalyzingEditor(tester);
    service.complete(createTestResult(possibleTimes: const <double>[2]));
    await tester.pumpAndSettle();
    expect(find.text('임팩트 후보 1개를 표시했어요'), findsOneWidget);
    expect(readEditorState(tester).flights, isEmpty);
    await tester.pump(AutoTrackNotifier.noticeDuration);
    await tester.pumpAndSettle();

    // 4초 영상의 2초 = 스크러버 가운데
    final Rect scrubberRect = tester.getRect(find.byType(BsScrubber));
    await tester.tapAt(scrubberRect.center);
    await tester.pumpAndSettle();
    expect(playback.position.value, const Duration(seconds: 2));
    // 상황 ④: 안내 문구 + 궤적 만들기, 상단 알림은 후보 장면 수
    expect(find.text('이 장면에서 공이 출발한 것 같아요'), findsOneWidget);
    expect(find.text('궤적 만들기'), findsOneWidget);
    expect(find.text('후보 장면 1곳'), findsOneWidget);

    await tester.tap(find.text('궤적 만들기'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, hasLength(1));
    final AutoTrackState autoTrackState = readEditorContainer(
      tester,
    ).read(autoTrackProvider);
    expect(autoTrackState.possibleShots, isEmpty);
    expect(find.text('궤적 만들기'), findsNothing);
  });

  testWidgets('스크러버의 타구 눈금을 누르면 그 타구를 선택하고 그 시각으로 이동', (
    WidgetTester tester,
  ) async {
    final (FakeAutoTrackService service, FakeEditorPlayback playback) =
        await _pumpAnalyzingEditor(tester);
    service.complete(createTestResult(confirmedTimes: const <double>[1, 3]));
    await tester.pumpAndSettle();
    await tester.pump(AutoTrackNotifier.noticeDuration);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, isNull);

    // 4초 영상의 3초 = 스크러버 폭의 3/4
    final Rect scrubberRect = tester.getRect(find.byType(BsScrubber));
    await tester.tapAt(
      Offset(
        scrubberRect.left + scrubberRect.width * 0.75,
        scrubberRect.center.dy,
      ),
    );
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, 1);
    expect(playback.position.value, const Duration(seconds: 3));
  });

  testWidgets('비디오 패널: 궤적 추가·삭제 버튼 없음, 분석할 영상이 있으면 자동 분석', (
    WidgetTester tester,
  ) async {
    final (FakeAutoTrackService service, _) = await _pumpAnalyzingEditor(
      tester,
    );
    service.complete(createTestResult(confirmedTimes: const <double>[1, 3]));
    await tester.pumpAndSettle();
    await tester.pump(AutoTrackNotifier.noticeDuration);
    readEditorContainer(
      tester,
    ).read(editorProvider.notifier).selectTab(EditorTab.video);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.text('궤적 추가'), findsNothing);
    expect(find.text('궤적 삭제'), findsNothing);

    await tester.ensureVisible(find.text('자동 분석'));
    await tester.tap(find.text('자동 분석'));
    await tester.pump();
    expect(service.analyzeCallCount, 2);
    expect(find.text('소리 분석 중'), findsOneWidget);
    readEditorContainer(tester).read(autoTrackProvider.notifier).cancel();
    await tester.pumpAndSettle();
  });

  testWidgets('분석할 영상이 없으면(웹·저장된 샷) 자동 분석 칸이 없음', (WidgetTester tester) async {
    await pumpEditorLayout(tester);
    readEditorContainer(
      tester,
    ).read(editorProvider.notifier).selectTab(EditorTab.video);
    await tester.pumpAndSettle();
    expect(find.text('자동 분석'), findsNothing);
    expect(find.text('궤적 추가'), findsNothing);
    expect(find.text('궤적 삭제'), findsNothing);
  });
}
