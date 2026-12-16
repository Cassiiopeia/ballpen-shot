import 'dart:async';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/home/application/analyzing_shot_marker.dart';
import 'package:ballpen_shot/core/failure/retry_exhausted_callback.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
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

  testRows('앱 재시작 표: 재예약, 시도 상한, 분석 중 꺼짐 지연·건너뛰기, 종료 사유', <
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
    '분석 도중 두 번 꺼진 샷은 시도 상한(3) 전에 건너뛰어 실패, 보관함 다시 분석은 새로 시작': () async {
      harness.reset();
      final MemoryShotRepository repository = MemoryShotRepository(
        readNow: () => harness.now,
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[createPendingShot('crashing', 9, 0)],
        ),
      );
      final List<Override> crashOverrides = <Override>[
        previousProcessExitProvider.overrideWith(
          (Ref ref) async => const PreviousProcessExit(
            reason: PreviousProcessExitReason.crash,
          ),
        ),
      ];
      // 실행 1·2: 분석 시작 > 분석 중 표식을 남긴 채 꺼짐
      for (int launch = 1; launch <= 2; launch++) {
        final ProviderContainer container = await harness.createContainer(
          repository: repository,
          extraOverrides: crashOverrides,
        );
        expect(harness.readJobs(container), hasLength(1));
        final ShotAnalysis analysis = harness
            .readShot(container, 'crashing')
            .analysis!;
        expect(analysis.attemptCount, launch);
        expect(analysis.interruptedAttemptCount, launch - 1);
      }

      // 실행 3: 두 번 꺼졌어도 낮은 메모리 마지막 시도 (#496), 실행 4: 또 꺼졌으면 건너뛰어 실패
      final ProviderContainer lastTryLaunch = await harness.createContainer(
        repository: repository,
          extraOverrides: crashOverrides,
      );
      expect(harness.readJobs(lastTryLaunch).single.isLowMemoryRetry, isTrue);
      final ProviderContainer thirdLaunch = await harness.createContainer(
        repository: repository,
          extraOverrides: crashOverrides,
      );
      expect(harness.readJobs(thirdLaunch), isEmpty);
      expect(harness.service.analyzeCallCount, 3);
      final ShotAnalysis skipped = harness
          .readShot(thirdLaunch, 'crashing')
          .analysis!;
      expect(skipped.status, ShotAnalysisStatus.failed);
      expect(skipped.failureReasonName, FailureReason.incompleteOperation.name);
      expect(
        skipped.attemptCount,
        lessThanOrEqualTo(ShotAnalysis.maximumAttemptCount),
      );
      expect(skipped.interruptedAttemptCount, 3);

      await harness.readCoordinator(thirdLaunch).reanalyzeShots(<String>[
        'crashing',
      ]);
      await settleBackgroundWork();
      expect(harness.readJobs(thirdLaunch), hasLength(1));
      final ShotAnalysis restarted = harness
          .readShot(thirdLaunch, 'crashing')
          .analysis!;
      expect(restarted.attemptCount, 1);
      expect(restarted.interruptedAttemptCount, 0);
    },
    '사유를 모르는 종료가 거듭돼도 실패로 끝내지 않고 알림 뒤 이어서 분석 (#526)': () async {
      harness.reset();
      final MemoryShotRepository repository = MemoryShotRepository(
        readNow: () => harness.now,
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[createPendingShot('swiped', 9, 0)],
        ),
      );
      for (int launch = 1; launch <= 5; launch++) {
        final ProviderContainer container = await harness.createContainer(
          repository: repository,
        );
        expect(harness.readJobs(container), hasLength(1), reason: '$launch');
        final ShotAnalysis analysis = harness
            .readShot(container, 'swiped')
            .analysis!;
        expect(analysis.status, ShotAnalysisStatus.pending);
        expect(analysis.attemptCount, 1, reason: '$launch');
        expect(
          container.read(libraryNoticeProvider)?.message,
          launch == 1
              ? isNull
              : LibraryNoticeNotifier.analysisResumedAfterExitMessage,
        );
      }
    },
    '두 번 꺼진 샷은 종료 사유(메모리 부족·크래시)와 무관하게 낮은 메모리 설정으로 한 번 더, 또 꺼지면 실패 (#281, #496)':
        () async {
          for (final PreviousProcessExitReason exitReason
              in <PreviousProcessExitReason>[
                PreviousProcessExitReason.lowMemory,
                PreviousProcessExitReason.crash,
              ]) {
            harness.reset();
            final MemoryShotRepository repository = MemoryShotRepository(
              readNow: () => harness.now,
              initialIndex: ShotLibraryIndex(
                shots: <Shot>[createPendingShot('low_memory', 9, 0)],
              ),
            );
            final List<Override> exitOverrides = <Override>[
              previousProcessExitProvider.overrideWith(
                (Ref ref) async => PreviousProcessExit(reason: exitReason),
              ),
            ];
            // 실행 1·2: 일반 시도, 실행 3: 낮은 메모리 마지막 시도, 실행 4: 실패
            final List<bool?> expectedRetryJobs = <bool?>[
              false,
              false,
              true,
              null,
            ];
            for (final bool? isLowMemoryRetry in expectedRetryJobs) {
              final ProviderContainer container = await harness.createContainer(
                repository: repository,
                extraOverrides: exitOverrides,
              );
              final List<AnalysisJob> jobs = harness.readJobs(container);
              final ShotAnalysis analysis = harness
                  .readShot(container, 'low_memory')
                  .analysis!;
              if (isLowMemoryRetry == null) {
                expect(jobs, isEmpty, reason: exitReason.name);
                expect(analysis.status, ShotAnalysisStatus.failed);
              } else {
                expect(
                  jobs.single.isLowMemoryRetry,
                  isLowMemoryRetry,
                  reason: exitReason.name,
                );
                expect(analysis.hasUsedLowMemoryRetry, isLowMemoryRetry);
              }
            }
          }
        },
    '분석 중 표식이 남았으면 재개를 늦추고 꺼진 샷은 맨 뒤로, 13개도 하나씩 분석': () async {
      harness.reset();
      harness.interruptedResumeDelay = const Duration(milliseconds: 100);
      await harness.markerStore.writeString(
        AnalyzingShotMarker.analyzingShotIdPreferenceKey,
        'shot_0',
      );
      final ProviderContainer container = await harness.createContainer(
        repository: MemoryShotRepository(
          readNow: () => harness.now,
          initialIndex: ShotLibraryIndex(
            shots: <Shot>[
              for (int index = 12; index >= 0; index--)
                createPendingShot('shot_$index', index, index == 0 ? 1 : 0),
            ],
          ),
        ),
      );
      expect(harness.readJobs(container), isEmpty);
      expect(
        harness.readShot(container, 'shot_0').analysis!.interruptedAttemptCount,
        1,
      );

      await Future<void>.delayed(const Duration(milliseconds: 200));
      await settleBackgroundWork();
      final List<String?> queuedShotIds = <String?>[
        for (final AnalysisJob job in harness.readJobs(container)) job.shotId,
      ];
      expect(queuedShotIds, hasLength(13));
      expect(queuedShotIds.first, 'shot_1');
      expect(queuedShotIds.last, 'shot_0');
      expect(harness.service.analyzeCallCount, 1);
      expect(harness.service.maximumConcurrentCount, 1);
    },
    '표식이 없거나 사용자 종료(Android)면 바로 재개하고 꺼진 횟수로 세지 않음, 분석이 끝나면 표식을 지움': () async {
      // 표식 > 직전 종료 사유
      final Map<String?, PreviousProcessExitReason> launches =
          <String?, PreviousProcessExitReason>{
            null: PreviousProcessExitReason.unknown,
            'interrupted': PreviousProcessExitReason.userRequested,
          };
      for (final MapEntry<String?, PreviousProcessExitReason> launch
          in launches.entries) {
        harness.reset();
        harness.interruptedResumeDelay = const Duration(hours: 1);
        if (launch.key case final String markedShotId) {
          await harness.markerStore.writeString(
            AnalyzingShotMarker.analyzingShotIdPreferenceKey,
            markedShotId,
          );
        }
        final ProviderContainer container = await harness.createContainer(
          repository: MemoryShotRepository(
            readNow: () => harness.now,
            initialIndex: ShotLibraryIndex(
              shots: <Shot>[createPendingShot('interrupted', 9, 1)],
            ),
          ),
          extraOverrides: <Override>[
            previousProcessExitProvider.overrideWith(
              (Ref ref) async => PreviousProcessExit(reason: launch.value),
            ),
          ],
        );
        expect(harness.readJobs(container), hasLength(1), reason: launch.key);
        expect(
          harness
              .readShot(container, 'interrupted')
              .analysis!
              .interruptedAttemptCount,
          0,
          reason: launch.key,
        );
        expect(
          await harness.markerStore.readString(
            AnalyzingShotMarker.analyzingShotIdPreferenceKey,
          ),
          'interrupted',
        );

        harness.service.complete(0, createTestResult());
        await settleBackgroundWork();
        expect(
          await harness.markerStore.readString(
            AnalyzingShotMarker.analyzingShotIdPreferenceKey,
          ),
          isEmpty,
        );
      }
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
