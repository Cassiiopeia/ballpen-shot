import 'dart:async';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import 'analysis_queue_test_support.dart';
import '../../support/table_test_runner.dart';

List<AnalysisJobStatus> _readStatuses(ProviderContainer container) =>
    <AnalysisJobStatus>[
      for (final AnalysisJob job in container.read(analysisQueueProvider))
        job.status,
    ];

/// 비동기 후속 처리(다음 영상 시작)가 끝나도록 한 번 양보
Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late QueueFakeAutoTrackService service;
  late ProviderContainer container;

  // 앞 화면 여부 (행마다 바꿈)
  bool isAppInForeground = true;

  void resetFixture() {
    service = QueueFakeAutoTrackService();
    isAppInForeground = true;
    container = ProviderContainer(
      overrides: createQueueOverrides(
        service,
        readIsAppInForeground: () => isAppInForeground,
      ),
    );
    addTearDown(container.dispose);
  }

  AnalysisQueueNotifier readNotifier() =>
      container.read(analysisQueueProvider.notifier);

  testRows('대기열 순차·취소 표: 하나씩 분석, 취소, 대기 제거, 뒤에 추가', <
    String,
    FutureOr<void> Function()
  >{
    '앱을 나갔다 온 분석의 실패는 실패로 남기지 않고 다시 분석': () async {
      resetFixture();
      readNotifier().enqueue(<String>['/a/one.mp4']);
      await _settle();
      readNotifier().noteAppLeftForeground();
      service.fail(0, Exception('decoder interrupted'));
      await _settle();
      expect(_readStatuses(container), <AnalysisJobStatus>[
        AnalysisJobStatus.analyzing,
      ]);
      expect(service.analyzeCallCount, 2);
    },
    '여러 영상은 고른 순서대로 하나씩만 분석하고 나머지는 대기': () async {
      resetFixture();
      readNotifier().enqueue(<String>[
        '/a/one.mp4',
        '/a/two.mp4',
        '/a/three.mp4',
      ]);
      await _settle();
      expect(_readStatuses(container), <AnalysisJobStatus>[
        AnalysisJobStatus.analyzing,
        AnalysisJobStatus.waiting,
        AnalysisJobStatus.waiting,
      ]);
      expect(service.analyzeCallCount, 1);

      service.complete(0, createTestResult(confirmedTimes: const <double>[1]));
      await _settle();
      expect(_readStatuses(container), <AnalysisJobStatus>[
        AnalysisJobStatus.finished,
        AnalysisJobStatus.analyzing,
        AnalysisJobStatus.waiting,
      ]);

      service.complete(1, createTestResult());
      await _settle();
      service.complete(2, createTestResult(possibleTimes: const <double>[2]));
      await _settle();

      final List<AnalysisJob> jobs = container.read(analysisQueueProvider);
      expect(jobs.map((AnalysisJob job) => job.outcome), <AnalysisJobOutcome?>[
        AnalysisJobOutcome.foundShots,
        AnalysisJobOutcome.notFound,
        AnalysisJobOutcome.foundPossibles,
      ]);
      expect(service.analyzeCallCount, 3);
      expect(service.maximumConcurrentCount, 1);
    },
    '분석 중 단계와 진행률이 해당 영상에만 반영되고 앞으로만 감 (경로가 물러나도)': () async {
      resetFixture();
      readNotifier().enqueue(<String>['/a/one.mp4', '/a/two.mp4']);
      await _settle();
      service.report(0, AutoTrackStage.confirmingImpact, 0.4);
      service.report(0, AutoTrackStage.findingBall, 0.2);
      final List<AnalysisJob> jobs = container.read(analysisQueueProvider);
      expect(jobs[0].progress.stage, AutoTrackStage.confirmingImpact);
      expect(jobs[0].progress.fraction, 0.4);
      expect(jobs[0].progress.startedAt, isNotNull);
      expect(jobs[1].progress.fraction, 0);
    },
    '분석 중인 영상을 취소하면 목록에서 빠지고 다음 영상이 시작됨': () async {
      resetFixture();
      readNotifier().enqueue(<String>['/a/one.mp4', '/a/two.mp4']);
      await _settle();
      final int firstJobId = container.read(analysisQueueProvider).first.id;

      readNotifier().cancel(firstJobId);
      await _settle();

      expect(service.runs[0].isCancelled, isTrue);
      final List<AnalysisJob> jobs = container.read(analysisQueueProvider);
      expect(jobs.map((AnalysisJob job) => job.fileName), <String>['two.mp4']);
      expect(jobs.single.status, AnalysisJobStatus.analyzing);
      expect(service.analyzeCallCount, 2);
      expect(service.maximumConcurrentCount, 1);
    },
    '대기 중인 영상을 빼면 분석 순서에서 건너뜀': () async {
      resetFixture();
      readNotifier().enqueue(<String>[
        '/a/one.mp4',
        '/a/two.mp4',
        '/a/three.mp4',
      ]);
      await _settle();
      final int secondJobId = container.read(analysisQueueProvider)[1].id;
      readNotifier().cancel(secondJobId);

      service.complete(0, createTestResult());
      await _settle();
      expect(service.analyzeCallCount, 2);
      expect(
        container
            .read(analysisQueueProvider)
            .map((AnalysisJob job) => job.fileName),
        <String>['one.mp4', 'three.mp4'],
      );
      expect(_readStatuses(container).last, AnalysisJobStatus.analyzing);
    },
    '분석 중에 영상을 더 고르면 대기열 뒤에 붙음': () async {
      resetFixture();
      readNotifier().enqueue(<String>['/a/one.mp4']);
      await _settle();
      readNotifier().enqueue(<String>['/a/two.mp4']);
      await _settle();
      expect(_readStatuses(container), <AnalysisJobStatus>[
        AnalysisJobStatus.analyzing,
        AnalysisJobStatus.waiting,
      ]);
      expect(service.analyzeCallCount, 1);
    },
    '끝난 영상은 지울 수 있고 진행 중인 영상은 dismiss로 지워지지 않음': () async {
      resetFixture();
      readNotifier().enqueue(<String>['/a/one.mp4', '/a/two.mp4']);
      await _settle();
      service.complete(0, createTestResult(confirmedTimes: const <double>[1]));
      await _settle();
      final List<AnalysisJob> jobs = container.read(analysisQueueProvider);

      readNotifier().dismiss(jobs[1].id);
      expect(container.read(analysisQueueProvider), hasLength(2));
      readNotifier().dismiss(jobs[0].id);
      expect(container.read(analysisQueueProvider), hasLength(1));

      service.complete(1, createTestResult());
      await _settle();
      readNotifier().dismissAllFinished();
      expect(container.read(analysisQueueProvider), isEmpty);
    },
  });

  testRows('분석 실패 표: 그 영상만 실패, 다음 영상 진행', <String, FutureOr<void> Function()>{
    '분석이 실패해도 그 영상만 실패로 두고 다음 영상을 진행': () async {
      resetFixture();
      readNotifier().enqueue(<String>['/a/one.mp4', '/a/two.mp4']);
      await _settle();
      service.fail(0, const AutoTrackFailedException('read failed'));
      await _settle();
      expect(_readStatuses(container), <AnalysisJobStatus>[
        AnalysisJobStatus.failed,
        AnalysisJobStatus.analyzing,
      ]);
      // 분석이 스스로 끝내지 못한 실패는 별도 사유로 남음
      expect(
        container.read(analysisQueueProvider).first.failureReason,
        FailureReason.incompleteOperation,
      );

      service.complete(1, createTestResult(confirmedTimes: const <double>[1]));
      await _settle();
      expect(_readStatuses(container).last, AnalysisJobStatus.finished);
    },
    '취소한 분석이 답 없이 남으면 대기 상한 뒤 버림 (시스템이 이어 가기를 끝낸 뒤 대기열이 멈춰 있지 않게, #320)':
        () async {
          final AutoTrackRun run = AutoTrackRun();
          final Future<void> waiting = run.abandonAfterCancel(
            Completer<void>().future,
            Duration.zero,
          );
          run.cancel();
          await expectLater(
            waiting,
            throwsA(isA<AutoTrackCancelledException>()),
          );
        },
    '앱 밖 실패는 실패로 남기지 않고 멈춤 > 앞 화면 복귀 시 그 영상부터 다시 (남은 영상 연쇄 실패 방지, #247)':
        () async {
          resetFixture();
          readNotifier().enqueue(<String>['/a/one.mp4', '/a/two.mp4']);
          await _settle();
          isAppInForeground = false;
          service.fail(0, const AutoTrackFailedException('read failed'));
          await _settle();
          expect(readNotifier().isPaused, isTrue);
          expect(_readStatuses(container), <AnalysisJobStatus>[
            AnalysisJobStatus.waiting,
            AnalysisJobStatus.waiting,
          ]);
          expect(service.analyzeCallCount, 1);

          isAppInForeground = true;
          readNotifier().resume();
          await _settle();
          expect(_readStatuses(container).first, AnalysisJobStatus.analyzing);
          expect(service.analyzeCallCount, 2);
        },
  });
}
