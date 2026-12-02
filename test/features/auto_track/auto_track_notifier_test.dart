import 'dart:async';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auto_track_test_factory.dart';
import 'synthetic_swing_source.dart';

void main() {
  group('AutoTrackRun', () {
    test('시간 제한을 넘으면 실패, 취소하면 기다리던 읽기가 즉시 풀림', () {
      fakeAsync((FakeAsync async) {
        final AutoTrackRun run = AutoTrackRun();
        Object? timeoutError;
        run
            .guard(Completer<int>().future, const Duration(seconds: 30))
            .catchError((Object error) {
              timeoutError = error;
              return 0;
            });
        async.elapse(const Duration(seconds: 31));
        expect(timeoutError, isA<AutoTrackFailedException>());

        Object? cancelError;
        run
            .guard(Completer<int>().future, const Duration(seconds: 30))
            .catchError((Object error) {
              cancelError = error;
              return 0;
            });
        run.cancel();
        async.flushMicrotasks();
        expect(cancelError, isA<AutoTrackCancelledException>());
        expect(
          run.throwIfCancelled,
          throwsA(isA<AutoTrackCancelledException>()),
        );
      });
    });
  });

  group('AutoTrackService 실패 처리', () {
    const SyntheticSwingScene scene = SyntheticSwingScene(
      impactTimes: <double>[2.0],
    );

    test('소리를 읽지 못하면 무음으로 계속해 타구를 찾음', () async {
      final SyntheticSwingSource source = SyntheticSwingSource(scene);
      final AutoTrackResult result = await const AutoTrackService().analyze(
        frameSource: source,
        audioSource: ThrowingAudioSource(),
        run: AutoTrackRun(),
      );
      expect(result.confirmedShots, hasLength(1));
      expect(result.confirmedShots.single.clickScore, 0);
    });

    test('솎아 읽기가 실패하면 분석 실패로 끝남', () async {
      final SyntheticSwingSource source = SyntheticSwingSource(scene)
        ..failingReadCall = 2;
      await expectLater(
        const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: AutoTrackRun(),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('사라진 구간 읽기가 실패하면 그 구간만 건너뜀', () async {
      // 거친 표본 35장 = 묶음 3번, 그다음 읽기가 구간 읽기
      final SyntheticSwingSource source = SyntheticSwingSource(scene)
        ..failingReadCall = 4;
      final AutoTrackResult result = await const AutoTrackService().analyze(
        frameSource: source,
        audioSource: source,
        run: AutoTrackRun(),
      );
      expect(result.confirmedShots, isEmpty);
    });

    test('진행률은 줄어들지 않고 단계 순서대로 1까지 감', () async {
      final SyntheticSwingSource source = SyntheticSwingSource(scene);
      final List<(AutoTrackStage, double)> reports =
          <(AutoTrackStage, double)>[];
      await const AutoTrackService().analyze(
        frameSource: source,
        audioSource: source,
        run: AutoTrackRun(
          onProgress: (AutoTrackStage stage, double progress) =>
              reports.add((stage, progress)),
        ),
      );
      expect(reports.length, greaterThan(5));
      for (int reportIndex = 1; reportIndex < reports.length; reportIndex++) {
        expect(
          reports[reportIndex].$2,
          greaterThanOrEqualTo(reports[reportIndex - 1].$2),
        );
        expect(
          reports[reportIndex].$1.index,
          greaterThanOrEqualTo(reports[reportIndex - 1].$1.index),
        );
      }
      expect(reports.first.$1, AutoTrackStage.readingSound);
      expect(reports.last, (AutoTrackStage.buildingTrajectory, 1.0));
    });

    test('취소하면 다음 읽기에서 중단', () async {
      final SyntheticSwingSource source = SyntheticSwingSource(scene);
      late final AutoTrackRun run;
      run = AutoTrackRun(
        onProgress: (AutoTrackStage stage, _) {
          if (stage == AutoTrackStage.findingImpact) run.cancel();
        },
      );
      await expectLater(
        const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: run,
        ),
        throwsA(isA<AutoTrackCancelledException>()),
      );
      expect(source.readFrameCount, lessThanOrEqualTo(15));
    });
  });

  group('AutoTrackNotifier', () {
    ProviderContainer createContainer(FakeAutoTrackService service) {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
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
        ],
      );
      addTearDown(container.dispose);
      container.listen(autoTrackProvider, (_, _) {});
      return container;
    }

    test('확인된 타구가 있으면 적용 대기, 적용 표시 뒤 알림이 잠깐 보였다 사라짐', () {
      fakeAsync((FakeAsync async) {
        final FakeAutoTrackService service = FakeAutoTrackService();
        final ProviderContainer container = createContainer(service);
        container.read(autoTrackProvider.notifier).start('video.mp4');
        async.flushMicrotasks();
        expect(
          container.read(autoTrackProvider).status,
          AutoTrackStatus.analyzing,
        );
        service.report(AutoTrackStage.findingImpact, 0.4);
        expect(container.read(autoTrackProvider).progress, 0.4);
        expect(
          container.read(autoTrackProvider).stage,
          AutoTrackStage.findingImpact,
        );
        service.complete(
          createTestResult(
            confirmedTimes: const <double>[2, 5],
            possibleTimes: const <double>[8],
          ),
        );
        async.flushMicrotasks();
        AutoTrackState state = container.read(autoTrackProvider);
        expect(state.status, AutoTrackStatus.awaitingApply);
        expect(state.confirmedShots, hasLength(2));
        expect(state.possibleShots, hasLength(1));

        container.read(autoTrackProvider.notifier).markApplied();
        state = container.read(autoTrackProvider);
        expect(state.status, AutoTrackStatus.idle);
        expect(state.notice, AutoTrackNotice.shotsApplied);
        expect(state.noticeCount, 2);
        async.elapse(AutoTrackNotifier.noticeDuration);
        expect(container.read(autoTrackProvider).notice, AutoTrackNotice.none);
        expect(container.read(autoTrackProvider).possibleShots, hasLength(1));
      });
    });

    test('후보만 있으면 표시 알림, 아무것도 없으면 못 찾음, 실패하면 실패 알림', () {
      fakeAsync((FakeAsync async) {
        for (final (AutoTrackResult? result, AutoTrackNotice expectedNotice)
            in <(AutoTrackResult?, AutoTrackNotice)>[
              (
                createTestResult(possibleTimes: const <double>[3]),
                AutoTrackNotice.possiblesMarked,
              ),
              (createTestResult(), AutoTrackNotice.notFound),
              (null, AutoTrackNotice.failed),
            ]) {
          final FakeAutoTrackService service = FakeAutoTrackService();
          final ProviderContainer container = createContainer(service);
          container.read(autoTrackProvider.notifier).start('video.mp4');
          async.flushMicrotasks();
          if (result == null) {
            service.fail(const AutoTrackFailedException('timed out'));
          } else {
            service.complete(result);
          }
          async.flushMicrotasks();
          expect(container.read(autoTrackProvider).notice, expectedNotice);
          expect(
            container.read(autoTrackProvider).status,
            AutoTrackStatus.idle,
          );
          async.elapse(AutoTrackNotifier.noticeDuration);
        }
      });
    });

    test('취소는 바로 평소 상태로 돌아가고 늦게 온 결과는 버림', () {
      fakeAsync((FakeAsync async) {
        final FakeAutoTrackService service = FakeAutoTrackService();
        final ProviderContainer container = createContainer(service);
        container.read(autoTrackProvider.notifier).start('video.mp4');
        async.flushMicrotasks();
        container.read(autoTrackProvider.notifier).cancel();
        expect(container.read(autoTrackProvider).status, AutoTrackStatus.idle);
        expect(service.lastRun!.isCancelled, isTrue);
        service.complete(createTestResult(confirmedTimes: const <double>[2]));
        async.flushMicrotasks();
        expect(container.read(autoTrackProvider).status, AutoTrackStatus.idle);
        expect(container.read(autoTrackProvider).confirmedShots, isEmpty);
      });
    });

    test('후보를 골라 궤적을 만들면 후보 목록에서 빠짐', () {
      fakeAsync((FakeAsync async) {
        final FakeAutoTrackService service = FakeAutoTrackService();
        final ProviderContainer container = createContainer(service);
        final AutoTrackNotifier notifier = container.read(
          autoTrackProvider.notifier,
        );
        notifier.start('video.mp4');
        async.flushMicrotasks();
        service.complete(createTestResult(possibleTimes: const <double>[3, 6]));
        async.flushMicrotasks();
        notifier.selectPossible(1);
        expect(
          container.read(autoTrackProvider).selectedPossible!.impactTime,
          const Duration(seconds: 6),
        );
        notifier.removeSelectedPossible();
        expect(container.read(autoTrackProvider).possibleShots, hasLength(1));
        expect(container.read(autoTrackProvider).selectedPossible, isNull);
        async.elapse(AutoTrackNotifier.noticeDuration);
      });
    });

    test('지원하지 않는 환경(웹)에서는 시작하지 않음', () {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          isAutoTrackSupportedProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);
      container.listen(autoTrackProvider, (_, _) {});
      container.read(autoTrackProvider.notifier).start('video.mp4');
      expect(container.read(autoTrackProvider).status, AutoTrackStatus.idle);
      expect(container.read(autoTrackProvider).canAnalyze, isFalse);
    });
  });
}
