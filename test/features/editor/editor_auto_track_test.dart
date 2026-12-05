import 'dart:async';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/presentation/auto_track_status_labels.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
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
import '../../support/table_test_runner.dart';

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
  testWidgets('자동 결과 적용 표: 확인된 타구 일괄 적용, 직접 찍은 점 보존, 후보로 궤적 만들기', (
    WidgetTester tester,
  ) async {
    await runRows(<String, FutureOr<void> Function()>{
      '확인된 타구는 한 번에 모두 적용, 되돌리기 한 번으로 취소': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        final (FakeAutoTrackService service, FakeEditorPlayback playback) =
            await _pumpAnalyzingEditor(tester);
        service.complete(
          createTestResult(confirmedTimes: const <double>[1, 3]),
        );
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
      },
      '이미 점을 찍었으면 덮어쓰지 않고 적용 알약으로 물어봄': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        final (FakeAutoTrackService service, _) = await _pumpAnalyzingEditor(
          tester,
        );
        await tester.tapAt(
          findViewportPosition(tester, const Offset(0.4, 0.3)),
        );
        // 분석 표시 고리가 계속 돌아 settle 대신 시간만 넘김
        await tester.pump(const Duration(milliseconds: 500));
        service.complete(
          createTestResult(confirmedTimes: const <double>[1, 3]),
        );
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
          state.flights
              .where((flight) => flight.impactTime == null)
              .single
              .points,
          hasLength(1),
        );
        await tester.pump(AutoTrackNotifier.noticeDuration);
      },
      '후보는 스크러버 눈금으로 두고, 눌러서 궤적 만들기': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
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
        expect(find.text('후보 1개'), findsOneWidget);

        await tester.tap(find.text('궤적 만들기'));
        await tester.pumpAndSettle();
        expect(readEditorState(tester).flights, hasLength(1));
        final AutoTrackState autoTrackState = readEditorContainer(
          tester,
        ).read(autoTrackProvider);
        expect(autoTrackState.possibleShots, isEmpty);
        expect(find.text('궤적 만들기'), findsNothing);
      },
      '분석 표시: 영상 가운데 대신 작은 알약(진행률), 눌러 펼치면 단계·취소, 진행률은 앞으로만, 실패는 펼친 채 다시 분석 (#167)':
          () async {
            // 이전 행의 화면·상태를 버림
            await tester.pumpWidget(const SizedBox());
            final (FakeAutoTrackService service, _) =
                await _pumpAnalyzingEditor(tester);
            Future<void> pumpFrames() =>
                tester.pump(const Duration(milliseconds: 400));
            await pumpFrames();
            // 접힌 알약: 단계 카드·취소 버튼은 숨김
            // 화면 밖 분석 연결 없음(편집 화면 안 분석) > 닫으면 멈춤 안내 (#215)
            expect(find.text('분석 0% · 닫으면 분석이 멈춰요'), findsOneWidget);
            expect(find.text('분석 취소'), findsNothing);
            await tester.tap(find.textContaining('분석 0%'));
            await pumpFrames();
            expect(
              find.text(
                AutoTrackStatusLabels.toActivityLine(
                  AutoTrackStage.readingSound,
                ),
              ),
              findsOneWidget,
            );
            expect(find.text('분석 취소'), findsOneWidget);

            service.report(AutoTrackStage.confirmingImpact, 0.7);
            await pumpFrames();
            // 분석 경로가 물러나 낮은 값이 와도 표시는 그대로
            service.report(AutoTrackStage.findingBall, 0.3);
            await pumpFrames();
            expect(find.textContaining('분석 70%'), findsOneWidget);
            expect(
              find.text(
                AutoTrackStatusLabels.toActivityLine(
                  AutoTrackStage.confirmingImpact,
                ),
              ),
              findsOneWidget,
            );

            service.fail(TimeoutException('read'));
            await pumpFrames();
            expect(find.text('시간 안에 분석하지 못했어요'), findsOneWidget);
            // 실패는 저절로 사라지지 않음
            await tester.pump(AutoTrackNotifier.noticeDuration);
            expect(find.text('시간 안에 분석하지 못했어요'), findsOneWidget);

            final AutoTrackRun failedRun = service.lastRun!;
            await tester.tap(find.text('다시 분석'));
            await tester.pump();
            expect(service.lastRun, isNot(same(failedRun)));
            await pumpFrames();
            expect(find.textContaining('분석 0%'), findsOneWidget);
            expect(tester.takeException(), isNull);
            readEditorContainer(
              tester,
            ).read(autoTrackProvider.notifier).cancel();
            await tester.pumpAndSettle();
          },
    });
  });
}
