import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_object_judge.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';

/// 분석 한 번의 내부 판단값 수집: 영상 메타, 소리, 거친 탐색, 구간 읽기 이상, 후보별 점수·판정, 단계 시간
/// 끝나면 한 묶음 텍스트로 DiagnosticSummaryLog에 기록 (영상 파일 이름은 넣고, 폴더 경로·영상 내용은 넣지 않음)
/// 메타 줄과 끝 요약은 분석 계측(AnalysisTrace)에도 전달
class AnalysisDiagnosticsRecorder {
  AnalysisDiagnosticsRecorder({required String videoFileName})
    : _videoDescription = videoFileName;

  final String _videoDescription;
  final List<String> _metaLines = <String>[];
  final List<String> _rangeLines = <String>[];
  final List<String> _candidateLines = <String>[];
  bool _isFinished = false;

  void _addMetaLine(String line) {
    _metaLines.add(line);
    AnalysisTrace.noted(line);
  }

  void recordVideoInfo(SwingVideoInfo videoInfo) {
    _addMetaLine(
      'video : fps=${videoInfo.framesPerSecond.toStringAsFixed(2)}'
      ' frames=${videoInfo.totalFrameCount}'
      ' duration=${videoInfo.durationSeconds.toStringAsFixed(2)}s'
      ' analysisSize=${videoInfo.analysisWidth}x${videoInfo.analysisHeight}',
    );
  }

  void recordSound({required bool hasAudio, required int transientCount}) {
    _addMetaLine(
      hasAudio
          ? 'sound : transients=$transientCount'
          : 'sound : none (silent or read failed)',
    );
  }

  void recordFootRegion({required int windowCount, required int ballCount}) {
    _addMetaLine('foot region : windows=$windowCount vanished=$ballCount');
  }

  void recordCoarse({
    required int frameCount,
    required int restBallCount,
    required int rangeCount,
  }) {
    _addMetaLine(
      'coarse : frames=$frameCount restBalls=$restBallCount ranges=$rangeCount',
    );
  }

  /// 구간 읽기 이상: 실패로 건너뜀 또는 읽은 프레임 수가 요청과 다름 (재시도 없음)
  void recordRangeReadProblem({
    required int firstFrameIndex,
    required int lastFrameIndex,
    required int requestedCount,
    required int readCount,
    Object? error,
  }) {
    _rangeLines.add(
      'range skipped : frames=$firstFrameIndex-$lastFrameIndex'
      ' requested=$requestedCount read=$readCount retries=0'
      '${error == null ? ' reason=count mismatch' : ' reason=$error'}',
    );
  }

  /// 후보 한 건: 시각, 종류, 타구 모양, 정지 공 근거, 신뢰도와 구성 점수, 궤적 점 수, 추적 요약, 판정 사유, 정지 물체 판정(다음 줄)
  void recordCandidate(ImpactCandidate candidate, String decision) {
    _candidateLines.add(
      'candidate : t=${candidate.timeSeconds.toStringAsFixed(2)}s'
      ' kind=${candidate.kind.name}'
      ' shape=${candidate.shotShape?.name ?? 'none'}'
      ' isWeakRestBall=${candidate.isWeakRestBall}'
      ' confidence=${candidate.confidence.toStringAsFixed(2)}'
      ' click=${candidate.clickScore.toStringAsFixed(2)}'
      ' hasMeaningfulSound=${candidate.hasMeaningfulSoundCandidate}'
      ' screenSpeed=${candidate.screenSpeedDiametersPerSecond.toStringAsFixed(1)}d/s'
      ' trackPoints=${candidate.trackPoints.length}'
      ' draftPoints=${candidate.draftPoints.length}'
      ' ${_describeTrace(candidate.flightTrace)}'
      ' slowMotion=${candidate.isSlowMotionSuspected}'
      ' ${_describeSanity(candidate.trajectorySanity)}'
      ' > $decision',
    );
    // 요약 한 줄 길이 제한 때문에 정지 물체 판정은 다음 줄
    if (candidate.restObject case final RestObjectJudgement restObject) {
      _candidateLines.add('rest object : ${restObject.describe()}');
    }
  }

  /// 끝까지 추적: 안 함 none, 했으면 연결+창에서 찾은 프레임, 놓친 프레임, 종료 사유
  static String _describeTrace(FlightTrace? trace) => trace == null
      ? 'tracked=none'
      : 'tracked=${trace.linkedFrameCount}+${trace.foundFrameCount}'
            ' missed=${trace.missedFrameCount} trackEnd=${trace.endReason.name}';

  /// 궤적 건전성: 검사 안 함 none, 이상 없음 ok, 이상 있음 보정 점 수·강등 사유
  static String _describeSanity(TrajectorySanityReport? report) {
    if (report == null) return 'sanity=none';
    if (!report.hasIssue) return 'sanity=ok';
    return 'sanity=corrected:${report.correctedPointCount}'
        ' demotion:${report.demotionReason ?? 'none'}'
        ' issues:[${report.issueDescriptions.join(' ; ')}]';
  }

  /// 성공 종료: 단계별 소요 시간 포함, 요약 기록
  void finishSuccess(AutoTrackResult autoTrackResult) {
    _finish(
      'result : success confirmed=${autoTrackResult.confirmedShots.length}'
      ' possible=${autoTrackResult.possibleShots.length}',
      stageMilliseconds: autoTrackResult.stageMilliseconds,
      analysisResult: autoTrackResult,
    );
  }

  /// 실패·취소 종료: 지금까지 모은 값으로 요약 기록
  void finishWithoutResult(String outcome, {Object? error}) {
    _finish(
      'result : $outcome${error == null ? '' : ' : $error'}',
      outcome: outcome,
      error: error,
    );
  }

  void _finish(
    String resultLine, {
    String outcome = 'success',
    Object? error,
    Map<String, int>? stageMilliseconds,
    AutoTrackResult? analysisResult,
  }) {
    if (_isFinished) return;
    _isFinished = true;
    final List<String> summaryLines = <String>[
      'analysis $_videoDescription',
      ..._metaLines,
      ..._rangeLines,
      ..._candidateLines,
      if (stageMilliseconds != null)
        'stage ms : ${stageMilliseconds.entries.map((MapEntry<String, int> stage) => '${stage.key}=${stage.value}').join(' ')}',
      resultLine,
    ];
    DiagnosticSummaryLog.record(summaryLines);
    AnalysisTrace.analysisFinished((
      outcome: outcome,
      summaryLines: summaryLines,
      error: error,
      stackTrace: error is Error ? error.stackTrace : null,
      analysisResult: analysisResult,
    ));
  }
}
