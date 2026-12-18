import 'dart:async';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_summary.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/analysis_status_labels.dart';
import 'package:ballpen_shot/core/lifecycle/analysis_continuation_changed_callback.dart';
import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_platform.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_session.dart';
import 'package:ballpen_shot/features/home/application/analysis_notification_prompt.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import '../../support/fake_permission.dart';
import '../../support/table_test_runner.dart';
import 'background_analysis_test_harness.dart';
import 'fake_analysis_continuation_platform.dart';

void main() {
  final BackgroundAnalysisHarness harness = BackgroundAnalysisHarness();
  late FakeAnalysisContinuationPlatform platform;
  late FakeNotificationAccess notificationAccess;
  late MemoryAppPreferenceStore preferenceStore;
  // 진단 받는 쪽에 간 방식 바뀜 '방식:사유' (#281)
  final List<String> continuationChanges = <String>[];

  /// 샷 2개를 넣은 컨테이너 (세션 구독, 이어 가기 방식·알림 권한 지정)
  Future<(ProviderContainer, List<Shot>)> createWithTwoShots({
    AnalysisContinuationMode startMode = AnalysisContinuationMode.continued,
    AppPermissionStatus notificationStatus = AppPermissionStatus.granted,
    String? startUnavailableReason,
  }) async {
    harness.reset();
    continuationChanges.clear();
    platform = FakeAnalysisContinuationPlatform(
      startMode: startMode,
      startUnavailableReason: startUnavailableReason,
    );
    notificationAccess = FakeNotificationAccess(status: notificationStatus);
    preferenceStore = MemoryAppPreferenceStore();
    final ProviderContainer container = await harness.createContainer(
      extraOverrides: [
        isAnalysisContinuationSupportedProvider.overrideWithValue(true),
        analysisContinuationPlatformProvider.overrideWithValue(platform),
        notificationAccessProvider.overrideWithValue(notificationAccess),
        appPreferenceStoreProvider.overrideWithValue(preferenceStore),
        analysisContinuationChangedCallbackProvider.overrideWithValue(
          ({required String modeName, String? unavailableReason}) =>
              continuationChanges.add('$modeName:$unavailableReason'),
        ),
      ],
    );
    container.read(analysisContinuationSessionProvider);
    final Shot first = await harness.importVideo(container);
    final Shot second = await harness.importVideo(container);
    return (container, <Shot>[first, second]);
  }

  AnalysisContinuationSession readSession(ProviderContainer container) =>
      container.read(analysisContinuationSessionProvider);

  List<AnalysisJobStatus> readStatuses(ProviderContainer container) =>
      <AnalysisJobStatus>[
        for (final AnalysisJob job in harness.readJobs(container)) job.status,
      ];

  testRows('앱 밖 분석 표: 시작·갱신·끝, 멈춤·재개(체크포인트), 취소 버튼, 완료 알림', <
    String,
    FutureOr<void> Function()
  >{
    '분석 묶음이 시작되면 이어 가기를 한 번 시작하고 진행을 갱신, 묶음이 끝나면 끝냄': () async {
      final (ProviderContainer container, _) = await createWithTwoShots();
      expect(platform.startCount, 1);
      harness.service.report(0, AutoTrackStage.findingBall, 0.5);
      await settleBackgroundWork();
      expect(platform.updates.last.currentNumber, 1);
      expect(platform.updates.last.totalCount, 2);
      expect(platform.updates.last.percent, 25);
      expect(
        AnalysisContinuationTexts.toProgressTitle(platform.updates.last),
        '분석 중 1/2',
      );
      // 메모리를 기다리면 알림이 분석 중이라고 하지 않음
      expect(
        AnalysisContinuationTexts.toProgressTitle(
          AnalysisContinuationProgress.fromJobs(
            container.read(analysisQueueProvider),
            isPaused: true,
          ),
        ),
        '잠시 멈춤 1/2',
      );
      // 분석 줄도 알림과 같은 말
      expect(
        AnalysisStatusLabels.formatBarTitle(
          AnalysisQueueSummary.fromJobs(container.read(analysisQueueProvider)),
          isPaused: true,
        ),
        '잠시 멈춤 1/2',
      );
      expect(
        AnalysisContinuationTexts.toCompletionTitle(
          const AnalysisContinuationProgress(
            currentNumber: 1,
            totalCount: 1,
            percent: 100,
            finishedCount: 0,
            failedCount: 1,
            hasActiveJob: false,
            memoryStoppedCount: 1,
          ),
        ),
        '메모리가 부족해 멈췄어요',
      );

      harness.service.complete(0, createTestResult());
      await settleBackgroundWork();
      harness.service.complete(1, createTestResult());
      await settleBackgroundWork();
      expect(platform.stopCount, 1);
      expect(platform.startCount, 1);
      // 앱이 앞이면 완료 알림 대신 분석 줄
      expect(platform.notificationTitles, isEmpty);
      expect(readSession(container).mode, AnalysisContinuationMode.unavailable);
      expect(continuationChanges, <String>[
        'continued:null',
        'unavailable:batchEnded',
      ]);
    },
    '이어 갈 수 없으면 앱을 나갈 때 멈추고, 돌아오면 끝나지 않은 샷부터 다시 (끝난 샷·시도 횟수 유지)': () async {
      final (
        ProviderContainer container,
        List<Shot> shots,
      ) = await createWithTwoShots(
        startMode: AnalysisContinuationMode.unavailable,
        startUnavailableReason: 'notificationNotGranted',
      );
      expect(continuationChanges, <String>[
        'unavailable:notificationNotGranted',
      ]);
      harness.service.complete(
        0,
        createTestResult(confirmedTimes: const <double>[1]),
      );
      await settleBackgroundWork();
      expect(
        harness.readShot(container, shots[1].id).analysis!.attemptCount,
        1,
      );

      readSession(container).handleAppLifecycleState(AppLifecycleState.paused);
      await settleBackgroundWork();
      expect(container.read(analysisQueueProvider.notifier).isPaused, isTrue);
      expect(harness.service.runs[1].isCancelled, isTrue);
      expect(readStatuses(container), <AnalysisJobStatus>[
        AnalysisJobStatus.finished,
        AnalysisJobStatus.waiting,
      ]);
      expect(harness.service.analyzeCallCount, 2);

      readSession(container).handleAppLifecycleState(AppLifecycleState.resumed);
      await settleBackgroundWork();
      expect(harness.service.analyzeCallCount, 3);
      expect(readStatuses(container).last, AnalysisJobStatus.analyzing);
      // 끝난 샷은 다시 분석하지 않고, 멈췄다 다시 시작한 샷은 시도 횟수를 다시 세지 않음
      expect(
        harness.readShot(container, shots[0].id).analysis!.status,
        ShotAnalysisStatus.finished,
      );
      expect(
        harness.readShot(container, shots[1].id).analysis!.attemptCount,
        1,
      );
    },
    '허락된 시간까지 이어 가다 시스템이 끝내면 멈추고 알림, 앱이 뒤에 있는 동안은 계속': () async {
      final (ProviderContainer container, _) = await createWithTwoShots(
        startMode: AnalysisContinuationMode.limited,
        notificationStatus: AppPermissionStatus.granted,
      );
      readSession(container).handleAppLifecycleState(AppLifecycleState.paused);
      expect(container.read(analysisQueueProvider.notifier).isPaused, isFalse);

      platform.emit(
        AnalysisContinuationEvent.continuationEnded,
        reason: 'timeout',
      );
      await settleBackgroundWork();
      expect(container.read(analysisQueueProvider.notifier).isPaused, isTrue);
      expect(continuationChanges, <String>[
        'limited:null',
        'unavailable:timeout',
      ]);
      expect(platform.notificationTitles, <String>['잠시 멈춤 1/2']);

      readSession(container).handleAppLifecycleState(AppLifecycleState.resumed);
      await settleBackgroundWork();
      expect(container.read(analysisQueueProvider.notifier).isPaused, isFalse);
      expect(platform.startCount, 2);
    },
    '진행 알림의 취소 버튼은 모든 분석을 취소하고 분석 기록을 지움': () async {
      final (ProviderContainer container, List<Shot> shots) =
          await createWithTwoShots();
      platform.emit(AnalysisContinuationEvent.cancelRequested);
      await settleBackgroundWork();
      expect(harness.readJobs(container), isEmpty);
      expect(harness.readShot(container, shots[0].id).analysis, isNull);
      expect(harness.readShot(container, shots[1].id).analysis, isNull);
      expect(platform.stopCount, 1);
    },
    '앱이 뒤에 있을 때 묶음이 끝나면 알림 권한이 있을 때만 완료 알림': () async {
      for (final AppPermissionStatus status in <AppPermissionStatus>[
        AppPermissionStatus.granted,
        AppPermissionStatus.denied,
      ]) {
        final (ProviderContainer container, _) = await createWithTwoShots(
          notificationStatus: status,
        );
        readSession(
          container,
        ).handleAppLifecycleState(AppLifecycleState.paused);
        harness.service.complete(0, createTestResult());
        await settleBackgroundWork();
        harness.service.complete(1, createTestResult());
        await settleBackgroundWork();
        await settleBackgroundWork();
        expect(
          platform.notificationTitles,
          status.isGranted ? <String>['분석 완료 2개'] : isEmpty,
        );
      }
    },
  });

  testRows(
    '알림 권한 시트 표: 긴 분석 판정, 묻지 않은 권한만, 알림 받기에서만 OS 요청',
    <String, FutureOr<void> Function()>{
      '한 개 분석은 지금 속도로 남은 예상이 30초 이상일 때만 긴 분석': () {
        final List<AnalysisJob> jobs = <AnalysisJob>[
          const AnalysisJob(
            id: 0,
            videoPath: '/a.mp4',
            status: AnalysisJobStatus.analyzing,
            progress: AnalysisProgress(fraction: 0.2),
          ),
        ];
        expect(
          AnalysisDurationPolicy.isLongAnalysis(
            jobs,
            analyzingElapsed: const Duration(seconds: 10),
          ),
          isTrue,
        );
        expect(
          AnalysisDurationPolicy.isLongAnalysis(
            jobs,
            analyzingElapsed: const Duration(seconds: 2),
          ),
          isFalse,
        );
      },
      '여러 샷을 시작하면 묻지 않은 권한일 때 시트, 알림 받기는 OS 요청 후 이어 가기 다시 시도': () async {
        final (ProviderContainer container, _) = await createWithTwoShots(
          startMode: AnalysisContinuationMode.unavailable,
          notificationStatus: AppPermissionStatus.notRequested,
        );
        container.listen(analysisNotificationPromptProvider, (_, _) {});
        harness.service.report(0, AutoTrackStage.findingBall, 0.1);
        await settleBackgroundWork();
        expect(
          container.read(analysisNotificationPromptProvider),
          AnalysisNotificationPromptState.requested,
        );

        platform.startMode = AnalysisContinuationMode.continued;
        container.read(analysisNotificationPromptProvider.notifier).markShown();
        await container
            .read(analysisNotificationPromptProvider.notifier)
            .accept();
        expect(notificationAccess.requestCount, 1);
        expect(platform.startCount, 2);
        expect(
          await preferenceStore.readBool(
            AnalysisNotificationPromptNotifier.hasAnsweredPreferenceKey,
          ),
          isTrue,
        );
      },
      '이미 답했거나 거절한 권한이면 시트를 띄우지 않음': () async {
        for (final bool hasAnswered in <bool>[true, false]) {
          final (ProviderContainer container, _) = await createWithTwoShots(
            notificationStatus: hasAnswered
                ? AppPermissionStatus.notRequested
                : AppPermissionStatus.denied,
          );
          await preferenceStore.writeBool(
            AnalysisNotificationPromptNotifier.hasAnsweredPreferenceKey,
            isEnabled: hasAnswered,
          );
          container.listen(analysisNotificationPromptProvider, (_, _) {});
          harness.service.report(0, AutoTrackStage.findingBall, 0.1);
          await settleBackgroundWork();
          expect(
            container.read(analysisNotificationPromptProvider),
            AnalysisNotificationPromptState.idle,
          );
          expect(notificationAccess.requestCount, 0);
        }
      },
    },
  );
}
