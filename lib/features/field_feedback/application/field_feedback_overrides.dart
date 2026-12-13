import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:ballpen_shot/core/failure/analysis_failure_callback.dart';
import 'package:ballpen_shot/core/failure/retry_exhausted_callback.dart';
import 'package:ballpen_shot/core/lifecycle/analysis_continuation_changed_callback.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_auto_reporter.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_bundle_builder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_live_sender.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_providers.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';
import 'package:ballpen_shot/features/field_feedback/application/previous_process_report.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';

// 자동 전송에 담는 오류 글 최대 길이
const int _maximumAutoReportErrorLength = 500;

/// 현장 피드백 provider 교체 목록: 분석 소스를 만들 때 세션 시작, 피드백 시트가 쓸 전송기·서버, 실패 알림
List<Override> buildFieldFeedbackOverrides({
  required FieldDebugRecorder recorder,
  required FieldFeedbackServer server,
  required FieldFeedbackLiveSender sender,
  required FieldFeedbackAutoReporter autoReporter,
  required PreviousProcessReport previousProcessReport,
}) {
  return <Override>[
    previousProcessReportProvider.overrideWithValue(previousProcessReport),
    // 앱 밖 이어 가기 방식·못 이어 가는 사유 기록 (#281)
    analysisContinuationChangedCallbackProvider.overrideWithValue(
      recorder.recordContinuation,
    ),
    // 상한 실패 세션의 방식: 지금 설정 방식 (서버는 quickest·fast·best 만 받음)
    retryExhaustedCallbackProvider.overrideWith(
      (Ref ref) =>
          ({
            required String videoPath,
            required int attemptCount,
            required String failureReasonName,
          }) {
            sender.reportRetryExhausted(
              videoPath: videoPath,
              attemptCount: attemptCount,
              failureReasonName: failureReasonName,
              modeName: ref.read(analysisAccuracyModeProvider).name,
            );
            unawaited(
              autoReporter.reportAnalysisFailure(
                _readFailureContext(
                  ref,
                  videoPath: videoPath,
                  trigger: 'retryExhausted',
                  failureReasonName: failureReasonName,
                  errorText: 'retry exhausted after $attemptCount attempts',
                  attemptCount: attemptCount,
                ),
              ),
            );
          },
    ),
    // 분석 실패 그 자리에서 자동 전송 (대기열·편집 화면 분석 공통)
    analysisFailureCallbackProvider.overrideWith(
      (Ref ref) =>
          ({
            required String videoPath,
            required String trigger,
            required String failureReasonName,
            required Object error,
            List<Map<String, Object?>>? queueJobs,
          }) => unawaited(
            autoReporter.reportAnalysisFailure(
              _readFailureContext(
                ref,
                videoPath: videoPath,
                trigger: trigger,
                failureReasonName: failureReasonName,
                errorText: _shortenErrorText('$error'),
                queueJobs: queueJobs,
              ),
            ),
          ),
    ),
    fieldFeedbackServicesProvider.overrideWithValue((
      sender: sender,
      server: server,
    )),
    // 분석 소스를 만드는 순간 = 분석 시작 (편집 화면·대기열 공통)
    swingSourcesFactoryProvider.overrideWith(
      (Ref ref) => (String videoPath) {
        recorder.beginAnalysis(
          videoPath: videoPath,
          modeName: ref.read(analysisAccuracyModeProvider).name,
        );
        return createDefaultSwingSources(videoPath);
      },
    ),
  ];
}

/// 실패 그 순간 상태 > 자동 전송 입력 (분석 방식, 그 영상의 샷 분석 기록, 대기열 작업 요약)
FieldFeedbackFailureContext _readFailureContext(
  Ref ref, {
  required String videoPath,
  required String trigger,
  required String failureReasonName,
  required String errorText,
  int? attemptCount,
  List<Map<String, Object?>>? queueJobs,
}) => (
  videoPath: videoPath,
  modeName: ref.read(analysisAccuracyModeProvider).name,
  trigger: trigger,
  failureReasonName: failureReasonName,
  errorText: errorText,
  attemptCount: attemptCount,
  shotAnalysis: FieldFeedbackBundleBuilder.describeShotAnalysis(
    _findShotOf(ref.read(shotLibraryProvider).value, videoPath)?.analysis,
  ),
  queueJobs: queueJobs,
);

/// 영상 경로가 같은 보관함 샷 (없으면 null)
Shot? _findShotOf(ShotLibraryState? library, String videoPath) {
  if (library == null) return null;
  for (final Shot shot in library.shots) {
    if (library.resolveFilePath(shot.videoRelativePath) == videoPath) {
      return shot;
    }
  }
  return null;
}

String _shortenErrorText(String errorText) =>
    errorText.length <= _maximumAutoReportErrorLength
    ? errorText
    : errorText.substring(0, _maximumAutoReportErrorLength);
