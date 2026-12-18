import 'dart:async';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/new_shot_mirror_notifier.dart';
import 'package:ballpen_shot/features/home/application/shared_video_batch.dart';
import 'package:ballpen_shot/features/home/application/shared_video_delivery.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import '../library/shot_test_factory.dart';
import '../../support/table_test_runner.dart';

import 'background_analysis_test_harness.dart';

void main() {
  final BackgroundAnalysisHarness harness = BackgroundAnalysisHarness();

  testRows('배경 분석 저장 표: 샷 먼저 생성, 완료 저장, 못 찾음·실패, 편집기 닫힘', <
    String,
    FutureOr<void> Function()
  >{
    '영상을 넣으면 궤적 없는 샷이 먼저 생기고 분석이 시작되며 시도 횟수가 기록됨': () async {
      harness.reset();
      final ProviderContainer container = await harness.createContainer();
      final Shot shot = await harness.importVideo(container);

      final Shot saved = harness.readShot(container, shot.id);
      expect(saved.content.flights, isEmpty);
      expect(saved.content.style, trajectoryPresets.first.style);
      expect(saved.content.isMirrored, isFalse);
      expect(saved.videoAspectRatio, 0.5);
      expect(saved.analysis!.status, ShotAnalysisStatus.pending);
      expect(saved.analysis!.attemptCount, 1);
      expect(harness.readJobs(container).single.shotId, shot.id);
      expect(
        harness.readJobs(container).single.status,
        AnalysisJobStatus.analyzing,
      );
      expect(
        container.read(shotAnalysisProgressProvider)[shot.id],
        const ShotAnalysisProgress.analyzing(0),
      );
    },
    '여러 영상을 가져오는 동안에는 분석을 시작하지 않음': () async {
      harness.reset();
      final ProviderContainer container = await harness.createContainer();
      final List<AnalysisJobStatus> statusesDuringImport =
          <AnalysisJobStatus>[];
      await harness
          .readCoordinator(container)
          .importVideos(
            <String>['/cache/a.mp4', '/cache/b.mp4'],
            readVideoAspectRatio: (String path) async {
              statusesDuringImport.addAll(
                harness.readJobs(container).map((job) => job.status),
              );
              return 0.5;
            },
          );
      expect(statusesDuringImport, <AnalysisJobStatus>[
        AnalysisJobStatus.waiting,
      ]);
      expect(
        harness.readJobs(container).first.status,
        AnalysisJobStatus.analyzing,
      );
    },
    '설정의 새 영상 좌우 반전은 가져온 새 샷에 적용': () async {
      harness.reset();
      await harness.markerStore.writeBool(
        NewShotMirrorNotifier.mirrorPreferenceKey,
        isEnabled: true,
      );
      final ProviderContainer container = await harness.createContainer(
        extraOverrides: [
          appPreferenceStoreProvider.overrideWithValue(harness.markerStore),
        ],
      );
      final Shot shot = await harness.importVideo(container);

      expect(harness.readShot(container, shot.id).content.isMirrored, isTrue);
    },
    '분석이 끝나면 열지 않아도 확인된 타구가 샷에 저장되고 요약이 남음': () async {
      harness.reset();
      final ProviderContainer container = await harness.createContainer();
      final Shot shot = await harness.importVideo(container);

      harness.now = DateTime(2026, 12, 2, 10, 3);
      harness.service.complete(
        0,
        createTestResult(
          confirmedTimes: const <double>[1, 4],
          possibleTimes: const <double>[7],
        ),
      );
      await settleBackgroundWork();

      final Shot saved = harness.readShot(container, shot.id);
      expect(saved.content.flights, hasLength(2));
      expect(
        saved.content.flights.first.impactTime,
        const Duration(seconds: 1),
      );
      expect(saved.content.style, trajectoryPresets.first.style);
      expect(saved.analysis!.status, ShotAnalysisStatus.finished);
      expect(saved.analysis!.confirmedShotCount, 2);
      expect(saved.analysis!.possibleShotCount, 1);
      expect(saved.analysis!.completedAt, harness.now);
      expect(saved.analysis!.pendingFlights, isEmpty);
      expect(container.read(shotAnalysisProgressProvider), isEmpty);
    },
    '타구를 못 찾거나 실패해도 영상은 궤적 없는 샷으로 남고 사유가 기록됨': () async {
      harness.reset();
      final ProviderContainer container = await harness.createContainer();
      final Shot notFoundShot = await harness.importVideo(container);
      final Shot failedShot = await harness.importVideo(container);

      harness.service.complete(0, createTestResult());
      await settleBackgroundWork();
      harness.service.fail(1, const AutoTrackFailedException('read failed'));
      await settleBackgroundWork();

      final Shot notFound = harness.readShot(container, notFoundShot.id);
      expect(notFound.content.flights, isEmpty);
      expect(notFound.analysis!.status, ShotAnalysisStatus.finished);
      expect(notFound.analysis!.confirmedShotCount, 0);

      final Shot failed = harness.readShot(container, failedShot.id);
      expect(failed.content.flights, isEmpty);
      expect(failed.analysis!.status, ShotAnalysisStatus.failed);
      expect(
        failed.analysis!.failureReasonName,
        FailureReason.incompleteOperation.name,
      );
      expect(failed.analysis!.completedAt, isNotNull);
    },
    '편집기가 구독을 끊어도(닫아도) 작업은 끝나고 저장됨': () async {
      harness.reset();
      final ProviderContainer container = await harness.createContainer();
      final Shot shot = await harness.importVideo(container);
      final EditorAnalysisLink link = harness
          .readCoordinator(container)
          .createEditorLink(shot.id)!;

      final List<EditorAnalysisPhase> phases = <EditorAnalysisPhase>[];
      final ProviderSubscription<EditorAnalysisSnapshot> editorSubscription =
          container.listen(
            link.snapshot,
            (_, EditorAnalysisSnapshot snapshot) => phases.add(snapshot.phase),
            fireImmediately: true,
          );
      harness.service.report(0, AutoTrackStage.confirmingImpact, 0.4);
      expect(container.read(link.snapshot).progress.fraction, 0.4);
      expect(
        container.read(link.snapshot).progress.stage,
        AutoTrackStage.confirmingImpact,
      );
      editorSubscription.close();

      harness.service.complete(
        0,
        createTestResult(confirmedTimes: const <double>[2]),
      );
      await settleBackgroundWork();

      expect(phases, everyElement(EditorAnalysisPhase.analyzing));
      expect(
        harness.readShot(container, shot.id).content.flights,
        hasLength(1),
      );
      expect(container.read(link.snapshot).phase, EditorAnalysisPhase.finished);
      expect(container.read(link.snapshot).autoTrackResult, isNotNull);
    },
    '공유받은 영상: 네이티브 응답 해석·안내 한 줄, 저장 안 한 편집·영상 저장 중이면 보관함에만 담음 (#332)': () {
      final SharedVideoBatch batch = SharedVideoBatch.fromMap(
        <Object?, Object?>{
          'videoPaths': <Object?>['/cache/a.mp4'],
          'rejectedCount': 1,
        },
      );
      expect(batch.videoPaths, <String>['/cache/a.mp4']);
      expect(batch.problemMessage, '일부 영상은 가져오지 못했어요. 다시 공유해 주세요');
      expect(
        const SharedVideoBatch(rejectedCount: 1).problemMessage,
        '영상만 가져올 수 있어요',
      );
      SharedVideoDelivery resolve({
        bool isHomeInFront = false,
        bool hasUnsavedEdit = false,
        bool isExportRunning = false,
      }) => SharedVideoDelivery.resolve(
        isHomeInFront: isHomeInFront,
        isOpeningVideo: false,
        hasUnsavedEdit: hasUnsavedEdit,
        isExportRunning: isExportRunning,
      );
      expect(resolve(isHomeInFront: true), SharedVideoDelivery.open);
      expect(resolve(), SharedVideoDelivery.closeScreensThenOpen);
      expect(resolve(hasUnsavedEdit: true), SharedVideoDelivery.addToLibrary);
      expect(resolve(isExportRunning: true), SharedVideoDelivery.addToLibrary);
    },
  });

  testRows(
    '사용자 편집 보존 표: 먼저 편집한 샷, 분석 뒤 편집, 보관함 다시 분석, 삭제 대기',
    <String, FutureOr<void> Function()>{
      '사용자가 먼저 편집·저장한 샷은 덮어쓰지 않고 적용 대기로 보관': () async {
        harness.reset();
        final ProviderContainer container = await harness.createContainer();
        final Shot shot = await harness.importVideo(container);

        await container
            .read(shotLibraryProvider.notifier)
            .saveShot(
              shotId: shot.id,
              sourceVideoPath: null,
              videoAspectRatio: 0.5,
              content: createTestShotContent(style: trajectoryPresets[3].style),
            );
        harness.service.complete(
          0,
          createTestResult(confirmedTimes: const <double>[1, 4]),
        );
        await settleBackgroundWork();

        final Shot saved = harness.readShot(container, shot.id);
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
        final Shot savedAgain = harness.readShot(container, shot.id);
        expect(savedAgain.analysis!.pendingFlights, isEmpty);
        expect(savedAgain.analysis!.confirmedShotCount, 2);
      },
      '분석이 끝난 뒤의 편집 저장과 분석 기록은 서로를 덮어쓰지 않음': () async {
        harness.reset();
        final ProviderContainer container = await harness.createContainer();
        final Shot shot = await harness.importVideo(container);
        harness.service.complete(
          0,
          createTestResult(confirmedTimes: const <double>[1]),
        );
        await settleBackgroundWork();

        await container
            .read(shotLibraryProvider.notifier)
            .saveShot(
              shotId: shot.id,
              sourceVideoPath: null,
              videoAspectRatio: 0.5,
              content: createTestShotContent(points: const <TrajectoryPoint>[]),
            );
        final Shot saved = harness.readShot(container, shot.id);
        expect(saved.content.flights, isEmpty);
        expect(saved.analysis!.status, ShotAnalysisStatus.finished);
        expect(saved.analysis!.confirmedShotCount, 1);
      },
      '보관함 다시 분석은 직접 고친 선도 새 결과로 교체하고, 대기·분석 중인 샷은 다시 넣지 않음': () async {
        harness.reset();
        final ProviderContainer container = await harness.createContainer();
        final Shot editedShot = await harness.importVideo(container);
        final Shot busyShot = await harness.importVideo(container);
        harness.service.complete(
          0,
          createTestResult(confirmedTimes: const <double>[1]),
        );
        await settleBackgroundWork();
        await container
            .read(shotLibraryProvider.notifier)
            .saveShot(
              shotId: editedShot.id,
              sourceVideoPath: null,
              videoAspectRatio: 0.5,
              content: createTestShotContent(),
            );
        expect(
          harness.readShot(container, editedShot.id).hasUserEditedFlights,
          isTrue,
        );

        await harness.readCoordinator(container).reanalyzeShots(<String>[
          editedShot.id,
          busyShot.id,
        ]);
        await settleBackgroundWork();
        // 분석 중인 샷은 그대로 1건, 고친 샷은 대기 줄 끝 (끝나기 전까지 고친 선 유지)
        expect(
          harness.readJobs(container).map((AnalysisJob job) => job.shotId),
          <String>[busyShot.id, editedShot.id],
        );
        final Shot waiting = harness.readShot(container, editedShot.id);
        expect(waiting.analysis!.shouldReplaceFlights, isTrue);
        expect(waiting.content.points, testTrajectoryPoints);

        harness.service.complete(1, createTestResult());
        await settleBackgroundWork();
        harness.service.complete(
          2,
          createTestResult(confirmedTimes: const <double>[2, 5]),
        );
        await settleBackgroundWork();
        final Shot replaced = harness.readShot(container, editedShot.id);
        expect(replaced.content.flights, hasLength(2));
        expect(replaced.hasUserEditedFlights, isFalse);
        expect(replaced.analysis!.pendingFlights, isEmpty);
      },
      '보관함 다시 분석이 실패·취소되거나 못 찾아도 기존 궤적은 남음': () async {
        harness.reset();
        final ProviderContainer container = await harness.createContainer();
        final Shot shot = await harness.importVideo(container);
        harness.service.complete(
          0,
          createTestResult(confirmedTimes: const <double>[1]),
        );
        await settleBackgroundWork();
        final List<BallFlight> savedFlights = harness
            .readShot(container, shot.id)
            .content
            .flights;

        Future<void> reanalyze() async {
          await harness.readCoordinator(container).reanalyzeShots(<String>[
            shot.id,
          ]);
          await settleBackgroundWork();
        }

        await reanalyze();
        harness.service.fail(1, const AutoTrackFailedException('read failed'));
        await settleBackgroundWork();
        expect(
          harness.readShot(container, shot.id).content.flights,
          savedFlights,
        );

        await reanalyze();
        harness.readCoordinator(container).cancelAnalysis(shot.id);
        await settleBackgroundWork();
        expect(
          harness.readShot(container, shot.id).content.flights,
          savedFlights,
        );

        await reanalyze();
        harness.service.complete(3, createTestResult());
        await settleBackgroundWork();
        expect(
          harness.readShot(container, shot.id).content.flights,
          savedFlights,
        );
      },
      '삭제 대기 중이면 분석이 빠지고, 되돌리면 다시 대기열에, 확정하면 실제로 삭제됨': () async {
        harness.reset();
        final ProviderContainer container = await harness.createContainer();
        final Shot shot = await harness.importVideo(container);
        final ShotDeletionNotifier deletion = container.read(
          shotDeletionProvider.notifier,
        );

        deletion.scheduleDeletion(<String>{shot.id});
        await settleBackgroundWork();
        expect(harness.readJobs(container), isEmpty);
        expect(
          harness.readShot(container, shot.id).analysis!.status,
          ShotAnalysisStatus.pending,
        );

        deletion.undoDeletion();
        await settleBackgroundWork();
        expect(harness.readJobs(container).single.shotId, shot.id);
        expect(harness.service.analyzeCallCount, 2);

        deletion.scheduleDeletion(<String>{shot.id});
        await deletion.commitPendingDeletion();
        await settleBackgroundWork();
        expect(
          container.read(shotLibraryProvider).requireValue.findShot(shot.id),
          isNull,
        );
        expect(container.read(shotDeletionProvider).hiddenShotIds, isEmpty);
      },
      '대기열 밖에서 만든 분석 중 샷도 대기열에 들어감 (#154)': () async {
        harness.reset();
        final ProviderContainer container = await harness.createContainer();
        final Shot? shot = await container
            .read(shotLibraryProvider.notifier)
            .createAnalyzingShot(
              sourceVideoPath: '/cache/swing.mp4',
              videoAspectRatio: 0.5,
              content: createTestShotContent(),
            );
        await settleBackgroundWork();

        expect(harness.readJobs(container).single.shotId, shot!.id);
        expect(harness.service.analyzeCallCount, 1);
        // 분석이 이미 대기열에 있으면 보관함이 또 바뀌어도 다시 넣지 않음
        await container.read(shotLibraryProvider.notifier).setFavorite(<String>{
          shot.id,
        }, isFavorite: true);
        await settleBackgroundWork();
        expect(harness.readJobs(container), hasLength(1));
      },
    },
  );
}
