import 'dart:async';

import 'package:ballpen_shot/features/auto_track/domain/device_memory_budget.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_device_trace.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_duration_estimator.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_method_settings.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'auto_track_test_factory.dart';
import 'synthetic_swing_source.dart';

void main() {
  const SyntheticSwingScene scene = SyntheticSwingScene(
    impactTimes: <double>[2.0],
  );

  testRows(
    '분석 실패·취소 표: 시간 제한, 소리·프레임 읽기 실패, 취소',
    <String, FutureOr<void> Function()>{
      '시간 제한을 넘으면 실패, 취소하면 기다리던 읽기가 즉시 풀림': () {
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
      },
      '전체 시간 상한을 넘으면 실패, 멈춰 있던 긴 간격은 상한에 덜 셈': () async {
        Duration elapsed = Duration.zero;
        final AutoTrackRun run = AutoTrackRun(readElapsed: () => elapsed);
        Future<int> readAfter(Duration wait) {
          elapsed += wait;
          return run.guard(Future<int>.value(1), const Duration(seconds: 30));
        }

        // 하루를 멈춰 있어도 3분으로 셈
        expect(await readAfter(const Duration(days: 1)), 1);
        for (int index = 0; index < 29; index++) {
          await readAfter(const Duration(minutes: 3));
        }
        await expectLater(
          readAfter(const Duration(minutes: 1)),
          throwsA(isA<AutoTrackFailedException>()),
        );
      },
      '소리를 읽지 못하면 무음으로 계속해 타구를 찾음': () async {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        final AutoTrackResult result = await const AutoTrackService().analyze(
          frameSource: source,
          audioSource: ThrowingAudioSource(),
          run: AutoTrackRun(),
        );
        expect(result.confirmedShots, hasLength(1));
        expect(result.confirmedShots.single.clickScore, 0);
      },
      '솎아 읽기가 실패하면 분석 실패로 끝남': () async {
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
      },
      '사라진 구간 읽기가 실패하면 그 구간만 건너뜀': () async {
        // 거친 표본 35장 = 묶음 3번, 그다음 읽기가 구간 읽기
        final SyntheticSwingSource source = SyntheticSwingSource(scene)
          ..failingReadCall = 4;
        final AutoTrackResult result = await const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: AutoTrackRun(),
        );
        expect(result.confirmedShots, isEmpty);
        // 타구 0개: 단계별 값 한 줄이 분석 요약에 남음 (#380)
        expect(
          DiagnosticSummaryLog.recentSummaries(maximumCount: 1).single,
          contains('zero shot : sound=- restPeak=- footAreas='),
        );
      },
      '세움으로 기다린 시간은 겹친 읽기에도 한 번만 셈 (#517)': () async {
        final AutoTrackRun run = AutoTrackRun()..holdGate.hold();
        final Stopwatch wall = Stopwatch()..start();
        final Future<List<int>> reads = Future.wait(<Future<int>>[
          run.guard(Future<int>.value(1), const Duration(seconds: 30)),
          run.guard(Future<int>.value(2), const Duration(seconds: 30)),
        ]);
        await Future<void>.delayed(const Duration(milliseconds: 200));
        run.holdGate.release();
        expect(await reads, <int>[1, 2]);
        expect(run.pausedMilliseconds, greaterThanOrEqualTo(150));
        expect(
          run.pausedMilliseconds,
          lessThanOrEqualTo(wall.elapsedMilliseconds),
        );
      },
      '분석 예상: 기록이 1.3배 넘게 다를 때만 범위 (#517)': () {
        ({double lowSeconds, double highSeconds})? rangeOf(
          List<double> records,
        ) => AnalysisDurationEstimator.estimate(
          methodSettings: AnalysisMethodSettings.fast,
          videoDurationSeconds: 10,
          recordedSecondsPerVideoSecond: records,
        )!.range;
        expect(rangeOf(<double>[30]), isNull);
        expect(rangeOf(<double>[30, 38]), isNull);
        expect(rangeOf(<double>[30, 60]), (lowSeconds: 300, highSeconds: 600));
      },
      '속도 기록: 타구를 못 찾아 일찍 끝난 분석은 빼기 (#517)': () async {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        final AutoTrackResult found = await const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: AutoTrackRun(),
        );
        double? ratioOf(List<AutoTrackCandidate> confirmedShots) =>
            AnalysisSpeedRecordNotifier.toRecordableRatio(
              AutoTrackResult(
                confirmedShots: confirmedShots,
                possibleShots: const <AutoTrackCandidate>[],
                framesPerSecond: found.framesPerSecond,
                stageMilliseconds: const <String, int>{'total': 20000},
                videoDurationSeconds: 10,
              ),
            );
        expect(ratioOf(found.confirmedShots), 2);
        expect(ratioOf(const <AutoTrackCandidate>[]), isNull);
      },
      '평소보다 비교: 기록 2건부터 (#517)': () {
        Duration? longestOf(List<double> records) =>
            AnalysisDurationEstimator.longestRecorded(
              videoDurationSeconds: 10,
              recordedSecondsPerVideoSecond: records,
            );
        expect(longestOf(<double>[30]), isNull);
        expect(longestOf(<double>[30, 38]), const Duration(seconds: 380));
      },
      '평소보다 오래: 1.2배를 넘고 60초 이상 더 지남, 짧은 영상 (#517)': () {
        bool isSlow(int elapsedSeconds, int longestSeconds) =>
            AnalysisDurationEstimator.isSlowerThanUsual(
              elapsed: Duration(seconds: elapsedSeconds),
              longest: Duration(seconds: longestSeconds),
            );
        // 짧은 영상: 배수는 넘어도 60초가 안 되면 말하지 않음
        expect(isSlow(50, 20), isFalse);
        expect(isSlow(80, 20), isTrue);
        // 긴 영상: 60초가 넘어도 1.2배 안이면 말하지 않음
        expect(isSlow(570, 500), isFalse);
        expect(isSlow(601, 500), isTrue);
      },
      '기기 상태 읽기가 실패·무응답이어도 분석 결과 그대로 (#1001)': () async {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        Future<AutoTrackResult> analyzeWith(
          Future<DeviceMemoryBudget?> Function() read,
        ) => const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: AutoTrackRun()..deviceTrace = AnalysisDeviceTrace(read),
        );
        for (final Future<DeviceMemoryBudget?> Function() read
            in <Future<DeviceMemoryBudget?> Function()>[
              () async => throw StateError('read failed'),
              () => Completer<DeviceMemoryBudget?>().future,
            ]) {
          expect((await analyzeWith(read)).confirmedShots, hasLength(1));
        }
      },
      '취소하면 다음 읽기에서 중단': () async {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        late final AutoTrackRun run;
        run = AutoTrackRun(
          onProgress: (AutoTrackStage stage, _) {
            if (stage == AutoTrackStage.findingBall) run.cancel();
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
      },
    },
  );
}
