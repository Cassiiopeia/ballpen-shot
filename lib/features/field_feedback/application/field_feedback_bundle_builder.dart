import 'dart:convert';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 피드백 시점 하나: 영상 재생 위치 + 짧은 메모
typedef FieldFeedbackMoment = ({Duration position, String memo});

/// 묶음 업로드 JSON 만들기: debug.json(분석 기록 + 최근 분석 요약 + 샷 분석 기록·판단값 + 직전 프로세스 + 화면의 결과 + 앱 로그), note.json(전체 메모 + 시점 목록)
/// 서버 요약이 읽는 키(stageMilliseconds, totalMs, stalls, error, result.confirmedShots·possibleShots)는 맨 위에 둠
abstract final class FieldFeedbackBundleBuilder {
  // debug.json 형식 판 (모양이 바뀌면 올림)
  static const int debugSchemaVersion = 1;
  // 담는 앱 로그 줄 수 (AppLogger 링 버퍼 최근 줄)
  static const int appLogLineCount = AppLogger.bufferCapacity;

  static List<int> buildDebugJsonBytes({
    required FieldDebugSession? session,
    required AutoTrackResult? editorResult,
    required DateTime createdAt,
    ShotAnalysis? shotAnalysis,
    Map<String, Object?>? analysisJudgement,
    Map<String, Object?>? previousProcess,
    Map<String, Object?>? lastAnalysis,
  }) => utf8.encode(
    jsonEncode(
      buildDebugJson(
        session: session,
        editorResult: editorResult,
        createdAt: createdAt,
        shotAnalysis: shotAnalysis,
        analysisJudgement: analysisJudgement,
        previousProcess: previousProcess,
        lastAnalysis: lastAnalysis,
      ),
    ),
  );

  /// debug.json 내용 (자동 전송은 autoReport 에 종류·사유·대기열 상태를 더함, 의견 보내기는 null)
  static Map<String, Object?> buildDebugJson({
    required FieldDebugSession? session,
    required AutoTrackResult? editorResult,
    required DateTime createdAt,
    ShotAnalysis? shotAnalysis,
    Map<String, Object?>? analysisJudgement,
    Map<String, Object?>? previousProcess,
    Map<String, Object?>? lastAnalysis,
    Map<String, Object?>? autoReport,
  }) {
    final Map<String, Object?>? analysis = session?.toDebugJson();
    // 결과: 분석이 낸 결과 우선 (편집기에 적용하면 화면 상태의 타구 목록은 비워짐), 없으면 화면 결과
    final AutoTrackResult? resultForSummary =
        session?.analysisResult ?? editorResult;
    return <String, Object?>{
      'schemaVersion': debugSchemaVersion,
      'createdAt': createdAt.toIso8601String(),
      'stageMilliseconds':
          analysis?['stageMilliseconds'] ?? editorResult?.stageMilliseconds,
      'totalMs':
          analysis?['totalMs'] ?? editorResult?.stageMilliseconds['total'],
      'stalls': analysis?['stalls'] ?? const <Object?>[],
      'error': analysis?['error'],
      'result': resultForSummary == null
          ? null
          : describeResult(resultForSummary),
      'analysis': analysis,
      // 이 프로세스의 가장 최근 분석 요약 (피드백 영상과 다른 영상일 수 있음, 프레임 읽기 지표 포함)
      'lastAnalysis': lastAnalysis,
      'shotAnalysis': describeShotAnalysis(shotAnalysis),
      // 이 영상의 최근 판단값 (AnalysisJudgement JSON, 샷이면 앱 재시작 뒤에도 파일에서, #69)
      'analysisJudgement': analysisJudgement,
      'previousProcess': previousProcess,
      'appLog': AppLogger.recentLines(maximumCount: appLogLineCount),
      'diagnosticSummaries': DiagnosticSummaryLog.recentSummaries(),
      'autoReport': autoReport,
    };
  }

  /// 보관함 샷의 분석 기록 > JSON (상태, 시도 횟수와 상한, 실패 사유, 끝난 시각), 기록이 없으면 null
  static Map<String, Object?>? describeShotAnalysis(ShotAnalysis? analysis) =>
      analysis == null
      ? null
      : <String, Object?>{
          'status': analysis.status.name,
          'attemptCount': analysis.attemptCount,
          'maximumAttemptCount': ShotAnalysis.maximumAttemptCount,
          'failureReason': analysis.failureReasonName,
          'completedAt': analysis.completedAt?.toIso8601String(),
          'confirmedShotCount': analysis.confirmedShotCount,
          'possibleShotCount': analysis.possibleShotCount,
        };

  /// note.json: {memo, points: [{timeMs, memo}]} (시점은 재생 위치 순)
  static List<int> buildNoteJsonBytes({
    required String memo,
    required List<FieldFeedbackMoment> moments,
  }) {
    final List<FieldFeedbackMoment> sortedMoments =
        List<FieldFeedbackMoment>.of(moments)..sort(
          (FieldFeedbackMoment first, FieldFeedbackMoment second) =>
              first.position.compareTo(second.position),
        );
    return utf8.encode(
      jsonEncode(<String, Object?>{
        'memo': memo.trim(),
        'points': <Map<String, Object?>>[
          for (final FieldFeedbackMoment moment in sortedMoments)
            <String, Object?>{
              'timeMs': moment.position.inMilliseconds,
              'memo': moment.memo.trim(),
            },
        ],
      }),
    );
  }

  /// 화면의 분석 결과 > JSON (확정·후보 타구: 시각, 점수, 점, 가상 구간, 장면 컷 숨김 시각, 추적 요약)
  static Map<String, Object?> describeResult(
    AutoTrackResult autoTrackResult,
  ) => <String, Object?>{
    'framesPerSecond': autoTrackResult.framesPerSecond,
    'stageMilliseconds': autoTrackResult.stageMilliseconds,
    'confirmedShots': <Map<String, Object?>>[
      for (final AutoTrackCandidate candidate in autoTrackResult.confirmedShots)
        _describeCandidate(candidate),
    ],
    'possibleShots': <Map<String, Object?>>[
      for (final AutoTrackCandidate candidate in autoTrackResult.possibleShots)
        _describeCandidate(candidate),
    ],
  };

  static Map<String, Object?> _describeCandidate(
    AutoTrackCandidate candidate,
  ) => <String, Object?>{
    'impactMs': candidate.impactTime.inMilliseconds,
    'confidence': candidate.confidence,
    'kind': candidate.kind.name,
    'shotShape': candidate.shotShape?.name,
    'clickScore': candidate.clickScore,
    'screenSpeedDiametersPerSecond': candidate.screenSpeedDiametersPerSecond,
    'launchSpeedMetersPerSecond': candidate.launchSpeedMetersPerSecond,
    'isSlowMotionSuspected': candidate.isSlowMotionSuspected,
    'hasTrajectoryDraft': candidate.hasTrajectoryDraft,
    'isObservedTrack': candidate.isObservedTrack,
    'clubCategoryName': candidate.clubCategoryName,
    'visibleUntilMs': candidate.visibleUntil?.inMilliseconds,
    'flightTrace': switch (candidate.flightTrace) {
      null => null,
      final trace => <String, Object?>{
        'linkedFrames': trace.linkedFrameCount,
        'foundFrames': trace.foundFrameCount,
        'missedFrames': trace.missedFrameCount,
        'endReason': trace.endReason.name,
      },
    },
    'points': <Map<String, Object?>>[
      for (final TrajectoryPoint point in candidate.points) point.toJson(),
    ],
    'launchPoints': <Map<String, Object?>>[
      for (final TrajectoryPoint point in candidate.launchPoints)
        point.toJson(),
    ],
    'virtualSpans': <Map<String, Object?>>[
      for (final TrajectoryVirtualSpan span in candidate.virtualSpans)
        span.toJson(),
    ],
    'hasCameraMotion': candidate.cameraMotion != null,
  };
}
