import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../analysis_queue/analysis_queue_test_support.dart';
import '../auto_track/auto_track_test_factory.dart';
import '../library/shot_test_factory.dart';

/// 비동기 후속 처리(저장, 다음 영상 시작)가 끝나도록 양보
Future<void> _settle() async {
  for (int turn = 0; turn < 5; turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late QueueFakeAutoTrackService service;
  late DateTime now;

  Future<ProviderContainer> createContainer({
    ShotRepository? repository,
    bool isAutoTrackSupported = true,
    bool isShotLibrarySupported = true,
  }) async {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        ...createQueueOverrides(service, isSupported: isAutoTrackSupported),
        shotRepositoryProvider.overrideWithValue(
          repository ?? MemoryShotRepository(readNow: () => now),
        ),
        isShotLibrarySupportedProvider.overrideWithValue(
          isShotLibrarySupported,
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(shotLibraryProvider.future);
    container.listen(backgroundAnalysisCoordinatorProvider, (_, _) {});
    await _settle();
    return container;
  }

  setUp(() {
    service = QueueFakeAutoTrackService();
    now = DateTime(2026, 12, 2, 10);
  });

  BackgroundAnalysisCoordinator readCoordinator(ProviderContainer container) =>
      container.read(backgroundAnalysisCoordinatorProvider);

  Shot readShot(ProviderContainer container, String shotId) =>
      container.read(shotLibraryProvider).requireValue.findShot(shotId)!;

  List<AnalysisJob> readJobs(ProviderContainer container) =>
      container.read(analysisQueueProvider);

  Future<Shot> importVideo(ProviderContainer container) async {
    final Shot? shot = await readCoordinator(
      container,
    ).importVideo(sourceVideoPath: '/cache/swing.mp4', videoAspectRatio: 0.5);
    await _settle();
    return shot!;
  }

  test('영상을 넣으면 궤적 없는 샷이 먼저 생기고 분석이 시작되며 시도 횟수가 기록됨', () async {
    final ProviderContainer container = await createContainer();
    final Shot shot = await importVideo(container);

    final Shot saved = readShot(container, shot.id);
    expect(saved.content.flights, isEmpty);
    expect(saved.content.style, trajectoryPresets.first.style);
    expect(saved.videoAspectRatio, 0.5);
    expect(saved.analysis!.status, ShotAnalysisStatus.pending);
    expect(saved.analysis!.attemptCount, 1);
    expect(readJobs(container).single.shotId, shot.id);
    expect(readJobs(container).single.status, AnalysisJobStatus.analyzing);
    expect(
      container.read(shotAnalysisProgressProvider)[shot.id],
      const ShotAnalysisProgress.analyzing(0),
    );
  });

  test('분석이 끝나면 열지 않아도 확인된 타구가 샷에 저장되고 요약이 남음', () async {
    final ProviderContainer container = await createContainer();
    final Shot shot = await importVideo(container);

    now = DateTime(2026, 12, 2, 10, 3);
    service.complete(
      0,
      createTestResult(
        confirmedTimes: const <double>[1, 4],
        possibleTimes: const <double>[7],
      ),
    );
    await _settle();

    final Shot saved = readShot(container, shot.id);
    expect(saved.content.flights, hasLength(2));
    expect(saved.content.flights.first.impactTime, const Duration(seconds: 1));
    expect(saved.content.style, trajectoryPresets.first.style);
    expect(saved.analysis!.status, ShotAnalysisStatus.finished);
    expect(saved.analysis!.confirmedShotCount, 2);
    expect(saved.analysis!.possibleShotCount, 1);
    expect(saved.analysis!.completedAt, now);
    expect(saved.analysis!.pendingFlights, isEmpty);
    expect(container.read(shotAnalysisProgressProvider), isEmpty);
  });

  test('타구를 못 찾거나 실패해도 영상은 궤적 없는 샷으로 남고 사유가 기록됨', () async {
    final ProviderContainer container = await createContainer();
    final Shot notFoundShot = await importVideo(container);
    final Shot failedShot = await importVideo(container);

    service.complete(0, createTestResult());
    await _settle();
    service.fail(1, const AutoTrackFailedException('read failed'));
    await _settle();

    final Shot notFound = readShot(container, notFoundShot.id);
    expect(notFound.content.flights, isEmpty);
    expect(notFound.analysis!.status, ShotAnalysisStatus.finished);
    expect(notFound.analysis!.confirmedShotCount, 0);

    final Shot failed = readShot(container, failedShot.id);
    expect(failed.content.flights, isEmpty);
    expect(failed.analysis!.status, ShotAnalysisStatus.failed);
    expect(
      failed.analysis!.failureReasonName,
      FailureReason.incompleteOperation.name,
    );
    expect(failed.analysis!.completedAt, isNotNull);
  });

  test('편집기가 구독을 끊어도(닫아도) 작업은 끝나고 저장됨', () async {
    final ProviderContainer container = await createContainer();
    final Shot shot = await importVideo(container);
    final EditorAnalysisLink link = readCoordinator(
      container,
    ).createEditorLink(shot.id)!;

    final List<EditorAnalysisPhase> phases = <EditorAnalysisPhase>[];
    final ProviderSubscription<EditorAnalysisSnapshot> editorSubscription =
        container.listen(
          link.snapshot,
          (_, EditorAnalysisSnapshot snapshot) => phases.add(snapshot.phase),
          fireImmediately: true,
        );
    service.report(0, AutoTrackStage.findingImpact, 0.4);
    expect(container.read(link.snapshot).progress, 0.4);
    expect(container.read(link.snapshot).stage, AutoTrackStage.findingImpact);
    editorSubscription.close();

    service.complete(0, createTestResult(confirmedTimes: const <double>[2]));
    await _settle();

    expect(phases, everyElement(EditorAnalysisPhase.analyzing));
    expect(readShot(container, shot.id).content.flights, hasLength(1));
    expect(container.read(link.snapshot).phase, EditorAnalysisPhase.finished);
    expect(container.read(link.snapshot).autoTrackResult, isNotNull);
  });

  test('사용자가 먼저 편집·저장한 샷은 덮어쓰지 않고 적용 대기로 보관', () async {
    final ProviderContainer container = await createContainer();
    final Shot shot = await importVideo(container);

    await container
        .read(shotLibraryProvider.notifier)
        .saveShot(
          shotId: shot.id,
          sourceVideoPath: null,
          videoAspectRatio: 0.5,
          content: createTestShotContent(style: trajectoryPresets[3].style),
        );
    service.complete(0, createTestResult(confirmedTimes: const <double>[1, 4]));
    await _settle();

    final Shot saved = readShot(container, shot.id);
    expect(saved.content.points, testTrajectoryPoints);
    expect(saved.content.flights, hasLength(1));
    expect(saved.content.style, trajectoryPresets[3].style);
    expect(saved.analysis!.status, ShotAnalysisStatus.finished);
    expect(saved.analysis!.confirmedShotCount, 2);
    expect(saved.analysis!.pendingFlights, hasLength(2));

    // 그 뒤 편집 저장은 분석 요약을 지우지 않고 적용 대기만 비움
    await container
        .read(shotLibraryProvider.notifier)
        .saveShot(
          shotId: shot.id,
          sourceVideoPath: null,
          videoAspectRatio: 0.5,
          content: createTestShotContent(),
        );
    final Shot savedAgain = readShot(container, shot.id);
    expect(savedAgain.analysis!.pendingFlights, isEmpty);
    expect(savedAgain.analysis!.confirmedShotCount, 2);
  });

  test('분석이 끝난 뒤의 편집 저장과 분석 기록은 서로를 덮어쓰지 않음', () async {
    final ProviderContainer container = await createContainer();
    final Shot shot = await importVideo(container);
    service.complete(0, createTestResult(confirmedTimes: const <double>[1]));
    await _settle();

    await container
        .read(shotLibraryProvider.notifier)
        .saveShot(
          shotId: shot.id,
          sourceVideoPath: null,
          videoAspectRatio: 0.5,
          content: createTestShotContent(points: const <TrajectoryPoint>[]),
        );
    final Shot saved = readShot(container, shot.id);
    expect(saved.content.flights, isEmpty);
    expect(saved.analysis!.status, ShotAnalysisStatus.finished);
    expect(saved.analysis!.confirmedShotCount, 1);
  });

  test('편집기의 다시 분석은 대기열에서 돌아 구독 없이도 끝나 저장되고, 앞에 남은 수를 알림', () async {
    final ProviderContainer container = await createContainer();
    final Shot shot = await importVideo(container);
    service.complete(0, createTestResult());
    await _settle();
    await importVideo(container);
    final EditorAnalysisLink link = readCoordinator(
      container,
    ).createEditorLink(shot.id)!;

    link.restartAnalysis();
    await _settle();

    expect(
      readShot(container, shot.id).analysis!.status,
      ShotAnalysisStatus.pending,
    );
    expect(container.read(link.snapshot).phase, EditorAnalysisPhase.waiting);
    expect(container.read(link.snapshot).waitingAheadCount, 1);

    service.complete(1, createTestResult());
    await _settle();
    service.complete(2, createTestResult(confirmedTimes: const <double>[2]));
    await _settle();

    final Shot saved = readShot(container, shot.id);
    expect(saved.content.flights, hasLength(1));
    expect(saved.analysis!.status, ShotAnalysisStatus.finished);
    expect(saved.analysis!.attemptCount, 1);
  });

  test('분석을 취소하면 작업이 빠지고 분석 기록이 지워짐', () async {
    final ProviderContainer container = await createContainer();
    final Shot shot = await importVideo(container);

    readCoordinator(container).createEditorLink(shot.id)!.cancelAnalysis();
    await _settle();

    expect(readJobs(container), isEmpty);
    expect(readShot(container, shot.id).analysis, isNull);
    expect(service.runs.single.isCancelled, isTrue);
  });

  test('샷을 삭제하면 그 샷의 작업도 빠지고 다음 영상으로 넘어감', () async {
    final ProviderContainer container = await createContainer();
    final Shot firstShot = await importVideo(container);
    final Shot secondShot = await importVideo(container);

    await container.read(shotLibraryProvider.notifier).deleteShots(<String>{
      firstShot.id,
    });
    await _settle();

    expect(readJobs(container).single.shotId, secondShot.id);
    expect(readJobs(container).single.status, AnalysisJobStatus.analyzing);
  });

  test('한 개만 고른 영상은 대기 줄 맨 앞으로', () async {
    final ProviderContainer container = await createContainer();
    await importVideo(container);
    final Shot waitingShot = await importVideo(container);
    final Shot urgentShot = (await readCoordinator(container).importVideo(
      sourceVideoPath: '/cache/now.mp4',
      videoAspectRatio: 0.5,
      shouldRunNext: true,
    ))!;

    expect(
      <String?>[
        for (final AnalysisJob job in readJobs(container).skip(1)) job.shotId,
      ],
      <String?>[urgentShot.id, waitingShot.id],
    );
  });

  group('앱 재시작', () {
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

    test('끝나지 않은 샷은 오래된 것부터 다시 대기열에, 시도 2회를 쓴 샷은 실패로 기록', () async {
      final ProviderContainer container = await createContainer(
        repository: MemoryShotRepository(
          readNow: () => now,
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
          for (final AnalysisJob job in readJobs(container)) job.shotId,
        ],
        <String?>['started_once', 'never_started'],
      );
      expect(readShot(container, 'started_once').analysis!.attemptCount, 2);
      expect(readShot(container, 'never_started').analysis!.attemptCount, 0);

      final ShotAnalysis exhausted = readShot(
        container,
        'started_twice',
      ).analysis!;
      expect(exhausted.status, ShotAnalysisStatus.failed);
      expect(
        exhausted.failureReasonName,
        FailureReason.incompleteOperation.name,
      );
      expect(readShot(container, 'no_record').analysis, isNull);
      expect(
        readShot(container, 'finished').analysis!.status,
        ShotAnalysisStatus.finished,
      );
    });

    test('두 번 꺼진 샷은 세 번째 실행에서 다시 분석하지 않음', () async {
      final MemoryShotRepository repository = MemoryShotRepository(
        readNow: () => now,
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[createPendingShot('crashing', 9, 0)],
        ),
      );
      for (int launch = 1; launch <= 2; launch++) {
        final ProviderContainer container = await createContainer(
          repository: repository,
        );
        expect(readJobs(container), hasLength(1));
        expect(readShot(container, 'crashing').analysis!.attemptCount, launch);
      }

      final ProviderContainer thirdLaunch = await createContainer(
        repository: repository,
      );
      expect(readJobs(thirdLaunch), isEmpty);
      expect(service.analyzeCallCount, 2);
      expect(
        readShot(thirdLaunch, 'crashing').analysis!.status,
        ShotAnalysisStatus.failed,
      );
    });
  });

  test('샷을 만들 수 없으면 null, 여러 영상은 샷 없이 분석 현황에 남음', () async {
    final ProviderContainer container = await createContainer(
      repository: CreateFailingShotRepository(),
    );
    expect(
      await readCoordinator(
        container,
      ).importVideo(sourceVideoPath: '/cache/swing.mp4', videoAspectRatio: 0.5),
      isNull,
    );
    await readCoordinator(container).importVideos(<String>[
      '/cache/one.mp4',
      '/cache/two.mp4',
    ], readVideoAspectRatio: (_) async => null);
    expect(readJobs(container), hasLength(2));
    expect(readJobs(container).first.shotId, isNull);
  });

  test('여러 영상은 고른 순서대로 샷이 되고 읽은 영상 비율을 기록', () async {
    final ProviderContainer container = await createContainer();
    await readCoordinator(container).importVideos(
      <String>['/cache/one.mp4', '/cache/two.mp4'],
      readVideoAspectRatio: (String videoFilePath) async =>
          videoFilePath.endsWith('one.mp4') ? 16 / 9 : null,
    );
    await _settle();

    final List<AnalysisJob> jobs = readJobs(container);
    expect(jobs, hasLength(2));
    expect(readShot(container, jobs.first.shotId!).videoAspectRatio, 16 / 9);
    expect(
      readShot(container, jobs.last.shotId!).videoAspectRatio,
      Shot.defaultVideoAspectRatio,
    );
    expect(jobs.first.videoPath, '/cache/one.mp4');
  });

  test('웹(저장·자동 분석 없음)에서는 샷을 만들지 않고 연결도 없음', () async {
    final ProviderContainer container = await createContainer(
      isAutoTrackSupported: false,
      isShotLibrarySupported: false,
    );
    final BackgroundAnalysisCoordinator coordinator = readCoordinator(
      container,
    );
    expect(coordinator.isAvailable, isFalse);
    expect(
      await coordinator.importVideo(
        sourceVideoPath: '/cache/swing.mp4',
        videoAspectRatio: 0.5,
      ),
      isNull,
    );
    expect(coordinator.createEditorLink('any'), isNull);
    expect(readJobs(container), isEmpty);
  });
}
