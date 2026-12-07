import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/analysis_work_metrics.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_bundle_builder.dart';
import 'package:ballpen_shot/features/field_feedback/application/last_analysis_persister.dart';
import 'package:ballpen_shot/features/field_feedback/application/previous_process_report.dart';
import 'package:ballpen_shot/features/field_feedback/data/app_log_file_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/last_analysis_file_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

/// 시험용 종료 사유 읽기 (고정 값)
class _FixedExitReader implements PreviousProcessExitReader {
  @override
  Future<PreviousProcessExit> read() async => PreviousProcessExit.unknown;
}

Map<String, Object?> _frameReaderOf(Map<String, Object?> summary) =>
    summary['frameReader']! as Map<String, Object?>;

void main() {
  testRows('현장 피드백 직전 분석 지표: 프레임 읽기 미기록 구분, 최근 분석 요약 파일 > 다음 실행 묶음', <
    String,
    FutureOr<void> Function()
  >{
    '프레임 읽기 요약: 기록 없으면 사용 여부 null(미기록), 썸네일 경로만이면 false, 순차 디코더면 true': () {
      final AnalysisWorkMetrics emptyMetrics = AnalysisWorkMetrics();
      expect(emptyMetrics.hasFrameReadRecord, isFalse);
      expect(
        emptyMetrics.frameReaderSummary['isSequentialDecoderUsed'],
        isNull,
      );

      final AnalysisWorkMetrics thumbnailOnlyMetrics = AnalysisWorkMetrics()
        ..addWork(
          workName: AnalysisWorkMetrics.nativeFrameReadWorkName,
          stageName: 'coarseRead',
          elapsedMicroseconds: 40000,
          itemCount: 4,
          sessionElapsedMilliseconds: 100,
        );
      expect(
        thumbnailOnlyMetrics.frameReaderSummary['isSequentialDecoderUsed'],
        isFalse,
      );
      expect(
        thumbnailOnlyMetrics.frameReaderSummary['thumbnailMsPerFrame'],
        10,
      );

      final AnalysisWorkMetrics sequentialMetrics = AnalysisWorkMetrics()
        ..addCount(AnalysisWorkMetrics.sequentialDecodedFrameCounterName, 8);
      expect(
        sequentialMetrics.frameReaderSummary['isSequentialDecoderUsed'],
        isTrue,
      );
    },
    '분석 중 끊긴 프로세스: 최근 분석 요약 파일이 다음 실행 previousProcess.lastAnalysis 로 (끝 null, 프레임 읽기 지표)':
        () async {
          final Directory supportDirectory = await Directory.systemTemp
              .createTemp('last_analysis_test');
          try {
            Future<Directory> resolveSupportDirectory() async =>
                supportDirectory;
            final FieldDebugRecorder recorder = FieldDebugRecorder();
            final LastAnalysisPersister persister = LastAnalysisPersister(
              store: LastAnalysisFileStore(
                resolveSupportDirectory: resolveSupportDirectory,
              ),
              readLatestSession: () => recorder.latestSession,
              readNow: () => DateTime(2026, 12, 5, 21, 49),
            );
            await persister.flushNow();
            recorder.beginAnalysis(
              videoPath: '/private/var/shot_1796290477451408_457e.mov',
              modeName: 'fast',
            );
            recorder.onStageStarted('coarseRead');
            recorder.onWorkTimed(
              AnalysisWorkMetrics.sequentialFrameReadWorkName,
              60000,
              6,
            );
            recorder.onCounted(
              AnalysisWorkMetrics.sequentialDecodedFrameCounterName,
              6,
            );
            await persister.flushNow();

            // 다음 실행: 직전 요약 넘겨받기
            final PreviousProcessReport nextProcessReport =
                PreviousProcessReport(
                  exitReader: _FixedExitReader(),
                  logStore: AppLogFileStore(
                    resolveSupportDirectory: resolveSupportDirectory,
                  ),
                  lastAnalysisStore: LastAnalysisFileStore(
                    resolveSupportDirectory: resolveSupportDirectory,
                  ),
                );
            await nextProcessReport.load();
            final Map<String, Object?> lastAnalysis =
                nextProcessReport.toJson()['lastAnalysis']!
                    as Map<String, Object?>;
            expect(
              lastAnalysis['videoFileName'],
              'shot_1796290477451408_457e.mov',
            );
            expect(lastAnalysis['mode'], 'fast');
            expect(lastAnalysis['outcome'], isNull);
            expect(lastAnalysis['savedAt'], '2026-12-05T21:49:00.000');
            expect(
              _frameReaderOf(lastAnalysis)['isSequentialDecoderUsed'],
              isTrue,
            );
            expect(_frameReaderOf(lastAnalysis)['sequentialMsPerFrame'], 10);
          } finally {
            await supportDirectory.delete(recursive: true);
          }
        },
    '묶음 debug.json: 이 프로세스 최근 분석 요약이 lastAnalysis 로 들어감 (피드백 영상과 달라도)': () {
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      recorder.beginAnalysis(videoPath: '/videos/other.mov', modeName: 'best');
      recorder.onCounted(AnalysisWorkMetrics.sequentialFallbackCounterName, 1);
      final Map<String, Object?> debugJson =
          jsonDecode(
                utf8.decode(
                  FieldFeedbackBundleBuilder.buildDebugJsonBytes(
                    session: null,
                    editorResult: null,
                    createdAt: DateTime(2026),
                    lastAnalysis: recorder.latestSession!.toLastAnalysisJson(
                      savedAt: DateTime(2026),
                    ),
                  ),
                ),
              )
              as Map<String, Object?>;
      final Map<String, Object?> frameReader = _frameReaderOf(
        debugJson['lastAnalysis']! as Map<String, Object?>,
      );
      expect(frameReader['isSequentialDecoderUsed'], isFalse);
      expect(frameReader['fallbackCount'], 1);
    },
    '실패 진단(#247, #281): 실패 순간 뒤 화면·마지막 앱 상태·디코더 메모·앱 밖 이어 가기를 fail 사건과 최근 분석 요약에 남김':
        () {
          final List<Map<String, Object?>> liveEvents =
              <Map<String, Object?>>[];
          final FieldDebugRecorder recorder = FieldDebugRecorder(
            onLiveEvent:
                (_, Map<String, Object?> liveEvent, {required bool isUrgent}) =>
                    liveEvents.add(liveEvent),
            readAppState: () => (isForeground: false, stateName: 'paused'),
          );
          const String decoderNote =
              '${AnalysisTrace.frameReaderNotePrefix}thumbnail fallback : read_failed';
          // 분석 전에 받은 이어 가기는 start 사건에, 분석 중 바뀜은 continuation 사건에
          recorder
            ..recordContinuation(modeName: 'continued')
            ..beginAnalysis(videoPath: '/videos/swing.mp4', modeName: 'best')
            ..recordContinuation(
              modeName: 'unavailable',
              unavailableReason: 'startForegroundFailed:IllegalStateException',
            )
            ..recordLifecycle('paused')
            ..onNoted('video : fps=30.00')
            ..onNoted(decoderNote)
            ..onAnalysisFinished((
              outcome: 'failed',
              summaryLines: const <String>[],
              error: StateError('Operation Interrupted'),
              stackTrace: null,
              analysisResult: null,
            ));
          expect(liveEvents.first['continuation'], <String, Object?>{
            'mode': 'continued',
            'reason': null,
          });
          const Map<String, Object?> endedContinuation = <String, Object?>{
            'mode': 'unavailable',
            'reason': 'startForegroundFailed:IllegalStateException',
          };
          expect(liveEvents[1], containsPair('type', 'continuation'));
          final Map<String, Object?> failEvent = liveEvents.last;
          expect(failEvent['type'], 'fail');
          expect(failEvent['continuation'], endedContinuation);
          expect(failEvent['appStateAtFailure'], <String, Object?>{
            'isForeground': false,
            'state': 'paused',
          });
          expect(failEvent['decoderNotes'], <String>[decoderNote]);
          final Map<String, Object?> lastAnalysis = recorder.latestSession!
              .toLastAnalysisJson(savedAt: DateTime(2026));
          expect(lastAnalysis['lastLifecycleState'], 'paused');
          expect(lastAnalysis['decoderNotes'], <String>[decoderNote]);

          // 성공은 실패 순간 앱 상태를 남기지 않음
          recorder
            ..beginAnalysis(videoPath: '/videos/next.mp4', modeName: 'best')
            ..onAnalysisFinished((
              outcome: 'success',
              summaryLines: const <String>[],
              error: null,
              stackTrace: null,
              analysisResult: null,
            ));
          expect(liveEvents.last['appStateAtFailure'], isNull);
        },
  });
}
