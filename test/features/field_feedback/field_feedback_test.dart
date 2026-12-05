import 'dart:async';
import 'dart:convert';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_bundle_builder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import '../auto_track/synthetic_swing_source.dart';
import 'field_feedback_test_fakes.dart';

/// 실시간 사건 모음 + 기록기
({FieldDebugRecorder recorder, List<Map<String, Object?>> liveEvents})
_createRecordingRecorder() {
  final List<Map<String, Object?>> liveEvents = <Map<String, Object?>>[];
  final FieldDebugRecorder recorder = FieldDebugRecorder(
    onLiveEvent:
        (_, Map<String, Object?> liveEvent, {required bool isUrgent}) =>
            liveEvents.add(liveEvent),
  );
  return (recorder: recorder, liveEvents: liveEvents);
}

AnalysisTraceProgress _progressAt(String stageName, double fraction) => (
  stageName: stageName,
  fraction: fraction,
  remainingMilliseconds: null,
  completedUnits: 0,
  plannedUnits: 0,
);

FieldFeedbackLiveSender _createSender(
  FieldDebugRecorder recorder,
  FakeFieldFeedbackServer server,
  MemoryFieldFeedbackOutboxStore store,
) => FieldFeedbackLiveSender(
  recorder: recorder,
  server: server,
  outboxStore: store,
  metaReader: FakeFieldFeedbackMetaReader(),
);

void main() {
  testRows('현장 디버깅: 기록기, 오프라인 재전송, 전송 실패에도 분석 결과 그대로', <
    String,
    FutureOr<void> Function()
  >{
    '기록기: 단계·진행·작업 시간·끝을 모으고 서버 계약 사건 이름으로 내보냄, 멈춤은 30초에 한 번': () {
      final (
        :FieldDebugRecorder recorder,
        :List<Map<String, Object?>> liveEvents,
      ) = _createRecordingRecorder();
      recorder.beginAnalysis(videoPath: '/videos/swing.mp4', modeName: 'fast');
      recorder
        ..onStageStarted('info')
        ..onProgress(_progressAt('readingSound', 0.1))
        ..onWorkTimed('nativeFrameRead', 2000, 12)
        ..onCounted('frameCacheHit', 4)
        ..onProgress(_progressAt('readingSound', 0.2))
        ..onProgress(_progressAt('findingBall', 0.3))
        ..onStageFinished('info', 5)
        ..recordLifecycle('paused')
        ..checkForStall(31000)
        ..checkForStall(62000);
      recorder.onAnalysisFinished((
        outcome: 'success',
        summaryLines: const <String>['result : success'],
        error: null,
        stackTrace: null,
        analysisResult: null,
      ));
      expect(
        liveEvents.map((Map<String, Object?> event) => event['type']).toList(),
        <String>[
          'start',
          'stage_start',
          'progress',
          'progress',
          'background',
          'stall',
          'finish',
        ],
      );
      final Map<String, Object?> debugJson = recorder
          .findRecentSession('/videos/swing.mp4')!
          .toDebugJson();
      expect(debugJson['stageMilliseconds'], <String, int>{'info': 5});
      expect(debugJson['stalls'], hasLength(1));
      final Map<String, Object?> metrics =
          debugJson['metrics']! as Map<String, Object?>;
      // 적중 4 / (적중 4 + 네이티브 12)
      expect(metrics['frameCacheHitRate'], 0.25);
      expect(metrics['frameReadBatches'], hasLength(1));
      // 진행 사건은 실시간이 아니어도 전부 기록
      expect(
        (debugJson['events']! as List<Object?>).where(
          (Object? event) =>
              (event! as Map<String, Object?>)['type'] == 'progress',
        ),
        hasLength(3),
      );
    },
    '오프라인 큐: 끊기면 파일에 쌓고, 다시 시작하면 세션 생성 > 사건 순서대로 재전송 > 파일 지움': () async {
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer()
        ..isOnline = false;
      final MemoryFieldFeedbackOutboxStore store =
          MemoryFieldFeedbackOutboxStore();
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      final FieldFeedbackLiveSender offlineSender = _createSender(
        recorder,
        server,
        store,
      );
      recorder.beginAnalysis(videoPath: '/videos/swing.mp4', modeName: 'best');
      recorder.onProgress(_progressAt('readingSound', 0.1));
      recorder.onAnalysisFinished((
        outcome: 'failed',
        summaryLines: const <String>[],
        error: StateError('boom'),
        stackTrace: null,
        analysisResult: null,
      ));
      await offlineSender.flush();
      expect(server.createdSessions, isEmpty);
      expect(store.savedJsonById, hasLength(1));

      // 앱 다시 시작: 새 전송기가 파일을 읽어 보냄
      server.isOnline = true;
      final FieldFeedbackLiveSender restartedSender = _createSender(
        FieldDebugRecorder(),
        server,
        store,
      );
      await restartedSender.start();
      restartedSender.dispose();
      expect(server.createdSessions, hasLength(1));
      expect(server.createdSessions.single['mode'], 'best');
      expect(
        server.receivedEvents.map(
          (Map<String, Object?> event) => event['type'],
        ),
        <String>['start', 'progress', 'fail'],
      );
      expect(store.savedJsonById, isEmpty);
    },
    '전송이 계속 실패해도 분석은 끝까지 같은 결과 (계측 켬·끔 비교)': () async {
      const SyntheticSwingScene scene = SyntheticSwingScene(
        impactTimes: <double>[2.0],
      );
      Future<AutoTrackResult> analyzeOnce() {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        return const AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: AutoTrackRun(),
        );
      }

      final AutoTrackResult withoutTrace = await analyzeOnce();
      final FakeFieldFeedbackServer server = FakeFieldFeedbackServer()
        ..isOnline = false;
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      final FieldFeedbackLiveSender sender = _createSender(
        recorder,
        server,
        MemoryFieldFeedbackOutboxStore(),
      );
      recorder.beginAnalysis(
        videoPath: '/videos/synthetic.mp4',
        modeName: 'fast',
      );
      AnalysisTrace.listener = recorder;
      final AutoTrackResult withTrace;
      try {
        withTrace = await analyzeOnce();
      } finally {
        AnalysisTrace.listener = null;
      }
      await sender.flush();
      expect(
        withTrace.confirmedShots,
        hasLength(withoutTrace.confirmedShots.length),
      );
      expect(
        withTrace.confirmedShots.map(
          (AutoTrackCandidate shot) => shot.impactTime,
        ),
        withoutTrace.confirmedShots.map(
          (AutoTrackCandidate shot) => shot.impactTime,
        ),
      );
      expect(
        withTrace.confirmedShots.single.points.map((point) => point.position),
        withoutTrace.confirmedShots.single.points.map(
          (point) => point.position,
        ),
      );
      final Map<String, Object?> debugJson = recorder
          .findRecentSession('/videos/synthetic.mp4')!
          .toDebugJson();
      expect(debugJson['outcome'], 'success');
      expect(debugJson['stageMilliseconds'], isNotEmpty);
      expect(server.createdSessions, isEmpty);
      // 편집기에 적용해 화면 타구 목록이 비어도 묶음 결과는 분석 결과 그대로
      final Map<String, Object?> bundleDebugJson =
          jsonDecode(
                utf8.decode(
                  FieldFeedbackBundleBuilder.buildDebugJsonBytes(
                    session: recorder.findRecentSession(
                      '/videos/synthetic.mp4',
                    ),
                    editorResult: const AutoTrackResult(
                      confirmedShots: <AutoTrackCandidate>[],
                      possibleShots: <AutoTrackCandidate>[],
                      framesPerSecond: 0,
                      stageMilliseconds: <String, int>{},
                    ),
                    createdAt: DateTime(2026),
                  ),
                ),
              )
              as Map<String, Object?>;
      expect(
        (bundleDebugJson['result']! as Map<String, Object?>)['confirmedShots'],
        hasLength(withoutTrace.confirmedShots.length),
      );
    },
    '상한 실패 알림은 fail 사건(사유·시도 횟수)을 보내고, 묶음 debug.json 에 샷 분석 기록·직전 프로세스가 들어감':
        () async {
          final FakeFieldFeedbackServer server = FakeFieldFeedbackServer();
          final FieldFeedbackLiveSender sender = _createSender(
            FieldDebugRecorder(),
            server,
            MemoryFieldFeedbackOutboxStore(),
          );
          sender.reportRetryExhausted(
            videoPath: '/videos/swing.mp4',
            attemptCount: 3,
            failureReasonName: 'incompleteOperation',
          );
          await sender.flush();
          final Map<String, Object?> failEvent = server.receivedEvents
              .singleWhere(
                (Map<String, Object?> event) => event['type'] == 'fail',
              );
          expect(failEvent['reason'], 'incompleteOperation');
          expect(failEvent['attemptCount'], 3);

          final Map<String, Object?> debugJson =
              jsonDecode(
                    utf8.decode(
                      FieldFeedbackBundleBuilder.buildDebugJsonBytes(
                        session: null,
                        editorResult: null,
                        createdAt: DateTime(2026),
                        shotAnalysis: ShotAnalysis(
                          status: ShotAnalysisStatus.failed,
                          attemptCount: 3,
                          completedAt: DateTime(2026, 12, 5),
                          failureReasonName: 'incompleteOperation',
                        ),
                        previousProcess: const PreviousProcessExit(
                          reason: PreviousProcessExitReason.packageUpdated,
                          rawReasonCode: 16,
                        ).toJson(),
                      ),
                    ),
                  )
                  as Map<String, Object?>;
          final Map<String, Object?> shotAnalysis =
              debugJson['shotAnalysis']! as Map<String, Object?>;
          expect(shotAnalysis['status'], 'failed');
          expect(shotAnalysis['attemptCount'], 3);
          expect(shotAnalysis['failureReason'], 'incompleteOperation');
          expect(
            (debugJson['previousProcess']!
                as Map<String, Object?>)['exitReason'],
            'packageUpdated',
          );
        },
  });
}
