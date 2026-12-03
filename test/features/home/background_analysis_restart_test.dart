import 'dart:async';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../library/shot_test_factory.dart';
import '../../support/table_test_runner.dart';

import 'background_analysis_test_harness.dart';

void main() {
  final BackgroundAnalysisHarness harness = BackgroundAnalysisHarness();

  Shot createPendingShot(String id, int hour, int attemptCount) =>
      createTestShot(
        id: id,
        createdAt: DateTime(2026, 12, 1, hour),
        content: createTestShotContent(points: const <TrajectoryPoint>[]),
        analysis: ShotAnalysis(
          status: ShotAnalysisStatus.pending,
          attemptCount: attemptCount,
        ),
      );

  testRows('앱 재시작 표: 끝나지 않은 샷 재예약, 시도 2회 상한', <
    String,
    FutureOr<void> Function()
  >{
    '끝나지 않은 샷은 오래된 것부터 다시 대기열에, 시도 2회를 쓴 샷은 실패로 기록': () async {
      harness.reset();
      final ProviderContainer container = await harness.createContainer(
        repository: MemoryShotRepository(
          readNow: () => harness.now,
          initialIndex: ShotLibraryIndex(
            shots: <Shot>[
              createPendingShot('never_started', 9, 0),
              createPendingShot('started_once', 8, 1),
              createPendingShot('started_twice', 7, 2),
              createTestShot(id: 'no_record', createdAt: DateTime(2026, 12, 1)),
              createTestShot(
                id: 'finished',
                createdAt: DateTime(2026, 11, 30),
                analysis: const ShotAnalysis(
                  status: ShotAnalysisStatus.finished,
                  attemptCount: 1,
                ),
              ),
            ],
          ),
        ),
      );

      expect(
        <String?>[
          for (final AnalysisJob job in harness.readJobs(container)) job.shotId,
        ],
        <String?>['started_once', 'never_started'],
      );
      expect(
        harness.readShot(container, 'started_once').analysis!.attemptCount,
        2,
      );
      expect(
        harness.readShot(container, 'never_started').analysis!.attemptCount,
        0,
      );

      final ShotAnalysis exhausted = harness
          .readShot(container, 'started_twice')
          .analysis!;
      expect(exhausted.status, ShotAnalysisStatus.failed);
      expect(
        exhausted.failureReasonName,
        FailureReason.incompleteOperation.name,
      );
      expect(harness.readShot(container, 'no_record').analysis, isNull);
      expect(
        harness.readShot(container, 'finished').analysis!.status,
        ShotAnalysisStatus.finished,
      );
    },
    '두 번 꺼진 샷은 세 번째 실행에서 다시 분석하지 않음': () async {
      harness.reset();
      final MemoryShotRepository repository = MemoryShotRepository(
        readNow: () => harness.now,
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[createPendingShot('crashing', 9, 0)],
        ),
      );
      for (int launch = 1; launch <= 2; launch++) {
        final ProviderContainer container = await harness.createContainer(
          repository: repository,
        );
        expect(harness.readJobs(container), hasLength(1));
        expect(
          harness.readShot(container, 'crashing').analysis!.attemptCount,
          launch,
        );
      }

      final ProviderContainer thirdLaunch = await harness.createContainer(
        repository: repository,
      );
      expect(harness.readJobs(thirdLaunch), isEmpty);
      expect(harness.service.analyzeCallCount, 2);
      expect(
        harness.readShot(thirdLaunch, 'crashing').analysis!.status,
        ShotAnalysisStatus.failed,
      );
    },
  });
}
