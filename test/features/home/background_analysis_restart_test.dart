import 'dart:async';
import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_recorder.dart';
import 'package:ballpen_shot/features/home/application/analyzing_shot_marker.dart';
import 'package:ballpen_shot/core/failure/retry_exhausted_callback.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../analysis_queue/analysis_queue_test_support.dart';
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
    '분석 중 삭제 > 되돌리기는 시도로 세지 않아 다시 켜도 분석을 이어 감 (#934)': () async {
      harness.reset();
      final MemoryShotRepository repository = MemoryShotRepository(
        readNow: () => harness.now,
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[createPendingShot('undone', 9, 0)],
        ),
      );
      final ProviderContainer container = await harness.createContainer(
        repository: repository,
      );
      for (int turn = 0; turn < 3; turn++) {
        final ShotDeletionNotifier deletion = container.read(
          shotDeletionProvider.notifier,
        );
        deletion.scheduleDeletion(<String>{'undone'});
        await settleBackgroundWork();
        deletion.undoDeletion();
        await settleBackgroundWork();
      }
      expect(harness.readShot(container, 'undone').analysis!.attemptCount, 1);
      container.dispose();

      final ProviderContainer relaunched = await harness.createContainer(
        repository: repository,
      );
      expect(harness.readJobs(relaunched), hasLength(1));
      expect(
        harness.readShot(relaunched, 'undone').analysis!.status,
        ShotAnalysisStatus.pending,
      );
    },
    '두 번 꺼진 샷은 실패가 아닌 멈춤: 자동 시작 없이 다음 샷 진행, 눌러서 낮은 메모리로 이어 함 (#526)': () async {
      for (final PreviousProcessExitReason exitReason
          in <PreviousProcessExitReason>[
            PreviousProcessExitReason.unknown,
            PreviousProcessExitReason.crash,
            PreviousProcessExitReason.lowMemory,
          ]) {
        harness.reset();
        await harness.markerStore.writeString(
          AnalyzingShotMarker.analyzingShotIdPreferenceKey,
          'crashing',
        );
        final MemoryShotRepository repository = MemoryShotRepository(
          readNow: () => harness.now,
          initialIndex: ShotLibraryIndex(
            shots: <Shot>[
              createPendingShot('next', 10, 0),
              createTestShot(
                id: 'crashing',
                createdAt: DateTime(2026, 12, 1, 9),
                content: createTestShotContent(
                  points: const <TrajectoryPoint>[],
                ),
                analysis: const ShotAnalysis(
                  status: ShotAnalysisStatus.pending,
                  attemptCount: 2,
                  interruptedAttemptCount: 1,
                ),
              ),
            ],
          ),
        );
        final ProviderContainer container = await harness.createContainer(
          repository: repository,
          extraOverrides: <Override>[
            previousProcessExitProvider.overrideWith(
              (Ref ref) async => PreviousProcessExit(reason: exitReason),
            ),
          ],
        );
        expect(
          <String?>[
            for (final AnalysisJob job in harness.readJobs(container))
              job.shotId,
          ],
          <String?>['next'],
          reason: exitReason.name,
        );
        expect(
          harness
              .readShot(container, 'crashing')
              .analysis!
              .isPausedByInterruptions,
          isTrue,
        );
        expect(
          container.read(libraryNoticeProvider)?.kind,
          LibraryNoticeKind.analysisPaused,
        );

        await harness.readCoordinator(container).resumePausedShot('crashing');
        await settleBackgroundWork();
        expect(
          harness
              .readJobs(container)
              .singleWhere((AnalysisJob job) => job.shotId == 'crashing')
              .isLowMemoryRetry,
          isTrue,
        );
        expect(
          harness
              .readShot(container, 'crashing')
              .analysis!
              .interruptedAttemptCount,
          1,
        );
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
        // 직전 실행이 이 샷을 분석하던 중
        await harness.markerStore.writeString(
          AnalyzingShotMarker.analyzingShotIdPreferenceKey,
          'interrupted',
        );
        harness.interruptedResumeDelay = Duration.zero;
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
    '다시 찾기 표: 끝난 방식 × 들어온 길, 결과가 나왔을 때만 1회 (#935)': () async {
      // 끝난 방식 > 다시 찾기를 쓴 수
      const Map<String, int> endings = <String, int>{
        'confirmed': 1,
        'possible': 1,
        'none': 0,
        'failed': 0,
        'cancelled': 0,
        'relaunched': 1,
      };
      for (final String entry in <String>['single', 'bulk', 'picked']) {
        for (final MapEntry<String, int> ending in endings.entries) {
          // 치는 순간 지정은 편집 화면 안 분석: 찾음만 셈을 부름, 다시 켜면 남지 않음
          final bool isPicked = entry == 'picked';
          if (isPicked && ending.key == 'relaunched') continue;
          final String reason = '$entry ${ending.key}';
          harness.reset();
          final MemoryShotRepository repository = MemoryShotRepository(
            readNow: () => harness.now,
            initialIndex: ShotLibraryIndex(
              shots: <Shot>[
                createTestShot(
                  id: 'shot',
                  createdAt: DateTime(2026, 12, 1),
                  analysis: const ShotAnalysis(
                    status: ShotAnalysisStatus.finished,
                  ),
                ),
              ],
            ),
          );
          ProviderContainer container = await harness.createContainer(
            repository: repository,
          );
          final ShotAnalysisRecorder recorder = container.read(
            shotAnalysisRecorderProvider,
          );
          await recorder.recordRefindRequested('shot');
          if (isPicked) {
            if (ending.value > 0) {
              await recorder.recordRefindResult('shot');
              // 같은 결과가 두 번 와도 한 번
              await recorder.recordRefindResult('shot');
            }
          } else {
            final BackgroundAnalysisCoordinator coordinator = harness
                .readCoordinator(container);
            await (entry == 'bulk'
                ? coordinator.reanalyzeShots(<String>['shot'])
                : coordinator.reanalyzeShot('shot'));
            await settleBackgroundWork();
            if (ending.key == 'relaunched') {
              container.dispose();
              harness.service = QueueFakeAutoTrackService();
              container = await harness.createContainer(repository: repository);
            }
            switch (ending.key) {
              case 'failed':
                harness.service.fail(0, StateError('broken'));
              case 'cancelled':
                harness.readCoordinator(container).cancelAnalysis('shot');
              default:
                harness.service.complete(
                  0,
                  createTestResult(
                    confirmedTimes: <double>[
                      if (ending.key != 'none' && ending.key != 'possible') 2,
                    ],
                    possibleTimes: <double>[if (ending.key == 'possible') 2],
                  ),
                );
            }
            await settleBackgroundWork();
          }
          final Shot shot = harness.readShot(container, 'shot');
          expect(shot.refindCount, ending.value, reason: reason);
          expect(shot.isRefindPending, ending.value == 0, reason: reason);
        }
      }
    },
    '거듭 꺼져 멈춘 샷은 하루 수를 돌려주고 이어 할 때 다시 셈 (#935)': () async {
      // 이번에 멈춤(꺼진 횟수 1 > 2), 이미 멈춰 있던 저장분
      for (final int interruptedBefore in <int>[1, 2]) {
        harness.reset();
        if (interruptedBefore == 1) {
          await harness.markerStore.writeString(
            AnalyzingShotMarker.analyzingShotIdPreferenceKey,
            'crashing',
          );
        }
        final DateTime today = DailyAnalysisCount.toDay(harness.now);
        final AppPreferenceStore preferences = MemoryAppPreferenceStore();
        await preferences.writeString(
          DailyAnalysisCountNotifier.preferenceKey,
          DailyAnalysisCount(day: today, count: 1).toJsonText(),
        );
        final ProviderContainer container = await harness.createContainer(
          repository: MemoryShotRepository(
            readNow: () => harness.now,
            initialIndex: ShotLibraryIndex(
              shots: <Shot>[
                createTestShot(
                  id: 'crashing',
                  createdAt: today,
                  analysis: ShotAnalysis(
                    status: ShotAnalysisStatus.pending,
                    attemptCount: 2,
                    interruptedAttemptCount: interruptedBefore,
                  ),
                ).copyWith(dailyCountedDay: () => today),
              ],
            ),
          ),
          extraOverrides: <Override>[
            appPreferenceStoreProvider.overrideWithValue(preferences),
            currentTimeProvider.overrideWithValue(() => harness.now),
          ],
        );
        await container.read(dailyAnalysisCountProvider.notifier).restored;
        await settleBackgroundWork();
        expect(container.read(dailyAnalysisCountProvider).count, 0);
        expect(
          harness.readShot(container, 'crashing').isDailyAnalysisUncounted,
          isTrue,
        );
        await harness.readCoordinator(container).resumePausedShot('crashing');
        await settleBackgroundWork();
        expect(container.read(dailyAnalysisCountProvider).count, 1);
      }
    },
    '결과 없이 끝났는데 돌려주기 전에 꺼진 샷은 다음 실행에서 한 번만 돌려줌 (#933)': () async {
      harness.reset();
      final DateTime today = DailyAnalysisCount.toDay(harness.now);
      Shot createCountedShot(String id, ShotAnalysis? analysis) =>
          createTestShot(
            id: id,
            createdAt: today,
            analysis: analysis,
          ).copyWith(dailyCountedDay: () => today);
      final MemoryShotRepository repository = MemoryShotRepository(
        readNow: () => harness.now,
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[
            createCountedShot(
              'failed',
              const ShotAnalysis(status: ShotAnalysisStatus.failed),
            ),
            createCountedShot(
              'nothing_found',
              const ShotAnalysis(status: ShotAnalysisStatus.finished),
            ),
            createCountedShot(
              'found',
              const ShotAnalysis(
                status: ShotAnalysisStatus.finished,
                possibleShotCount: 1,
              ),
            ),
            createCountedShot('cancelled', null),
          ],
        ),
      );
      final AppPreferenceStore preferences = MemoryAppPreferenceStore();
      await preferences.writeString(
        DailyAnalysisCountNotifier.preferenceKey,
        DailyAnalysisCount(day: today, count: 4).toJsonText(),
      );
      // 두 번 켜도 한 번만 돌려줌
      for (int launch = 1; launch <= 2; launch++) {
        final ProviderContainer container = await harness.createContainer(
          repository: repository,
          extraOverrides: <Override>[
            appPreferenceStoreProvider.overrideWithValue(preferences),
            currentTimeProvider.overrideWithValue(() => harness.now),
          ],
        );
        await container.read(dailyAnalysisCountProvider.notifier).restored;
        await settleBackgroundWork();
        expect(
          container.read(dailyAnalysisCountProvider).count,
          2,
          reason: '$launch',
        );
        for (final (String id, bool isUncounted, DateTime? countedDay)
            in <(String, bool, DateTime?)>[
              ('failed', true, null),
              ('nothing_found', true, null),
              ('found', false, null),
              ('cancelled', false, today),
            ]) {
          final Shot shot = harness.readShot(container, id);
          expect(shot.isDailyAnalysisUncounted, isUncounted, reason: id);
          expect(shot.dailyCountedDay, countedDay, reason: id);
        }
      }
    },
  });
}
