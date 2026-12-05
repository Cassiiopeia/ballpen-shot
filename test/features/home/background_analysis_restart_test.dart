import 'dart:async';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/core/failure/retry_exhausted_callback.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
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

  testRows('앱 재시작 표: 끝나지 않은 샷 재예약, 시도 3회 상한, 종료 사유별 시도 제외', <
    String,
    FutureOr<void> Function()
  >{
    '끝나지 않은 샷은 오래된 것부터 다시 대기열에, 시도 3회를 쓴 샷은 실패로 기록': () async {
      harness.reset();
      final ProviderContainer container = await harness.createContainer(
        repository: MemoryShotRepository(
          readNow: () => harness.now,
          initialIndex: ShotLibraryIndex(
            shots: <Shot>[
              createPendingShot('never_started', 9, 0),
              createPendingShot('started_once', 8, 1),
              createPendingShot('started_thrice', 7, 3),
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
          .readShot(container, 'started_thrice')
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
    '세 번 꺼진 샷은 네 번째 실행에서 다시 분석하지 않음': () async {
      harness.reset();
      final MemoryShotRepository repository = MemoryShotRepository(
        readNow: () => harness.now,
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[createPendingShot('crashing', 9, 0)],
        ),
      );
      for (int launch = 1; launch <= 3; launch++) {
        final ProviderContainer container = await harness.createContainer(
          repository: repository,
        );
        expect(harness.readJobs(container), hasLength(1));
        expect(
          harness.readShot(container, 'crashing').analysis!.attemptCount,
          launch,
        );
      }

      final ProviderContainer fourthLaunch = await harness.createContainer(
        repository: repository,
      );
      expect(harness.readJobs(fourthLaunch), isEmpty);
      expect(harness.service.analyzeCallCount, 3);
      expect(
        harness.readShot(fourthLaunch, 'crashing').analysis!.status,
        ShotAnalysisStatus.failed,
      );
    },
    '앱 업데이트·사용자 종료는 시도로 세지 않고, 크래시·메모리 부족·알 수 없음은 그대로 셈': () async {
      // 종료 사유 > (직전 시도 3회를 쓴 샷이 다시 분석되는지, 되돌린 뒤 시도 횟수)
      final Map<PreviousProcessExitReason, (bool, int)> expectations =
          <PreviousProcessExitReason, (bool, int)>{
            PreviousProcessExitReason.packageUpdated: (true, 3),
            PreviousProcessExitReason.userRequested: (true, 3),
            PreviousProcessExitReason.crash: (false, 3),
            PreviousProcessExitReason.lowMemory: (false, 3),
            PreviousProcessExitReason.unknown: (false, 3),
          };
      for (final MapEntry<PreviousProcessExitReason, (bool, int)> row
          in expectations.entries) {
        harness.reset();
        final ProviderContainer container = await harness.createContainer(
          repository: MemoryShotRepository(
            readNow: () => harness.now,
            initialIndex: ShotLibraryIndex(
              shots: <Shot>[createPendingShot('interrupted', 9, 3)],
            ),
          ),
          extraOverrides: <Override>[
            previousProcessExitProvider.overrideWith(
              (Ref ref) async => PreviousProcessExit(reason: row.key),
            ),
          ],
        );
        final ShotAnalysis analysis = harness
            .readShot(container, 'interrupted')
            .analysis!;
        expect(
          harness.readJobs(container).isNotEmpty,
          row.value.$1,
          reason: row.key.name,
        );
        expect(
          analysis.status,
          row.value.$1 ? ShotAnalysisStatus.pending : ShotAnalysisStatus.failed,
          reason: row.key.name,
        );
        // 제외된 샷은 3 > 2 로 되돌린 뒤 다시 시작해 3, 상한 도달 실패는 3 그대로
        expect(analysis.attemptCount, row.value.$2, reason: row.key.name);
      }
    },
    '상한 도달 실패는 알림 콜백에 영상 경로·시도 횟수·사유를 전달': () async {
      harness.reset();
      final List<(String, int, String)> reports = <(String, int, String)>[];
      await harness.createContainer(
        repository: MemoryShotRepository(
          readNow: () => harness.now,
          initialIndex: ShotLibraryIndex(
            shots: <Shot>[createPendingShot('exhausted', 9, 3)],
          ),
        ),
        extraOverrides: <Override>[
          retryExhaustedCallbackProvider.overrideWithValue(
            ({
              required String videoPath,
              required int attemptCount,
              required String failureReasonName,
            }) => reports.add((videoPath, attemptCount, failureReasonName)),
          ),
        ],
      );
      expect(reports, hasLength(1));
      expect(reports.single.$2, 3);
      expect(reports.single.$3, FailureReason.incompleteOperation.name);
    },
  });
}
