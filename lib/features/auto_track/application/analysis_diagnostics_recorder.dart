import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_formatter.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_log.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';

/// 분석 한 번의 내부 판단값 수집: 영상 메타, 소리, 거친 탐색, 구간 읽기 이상, 후보별 점수·판정, 단계 시간
/// 끝나면 구조화 판단값(AnalysisJudgementLog)과 텍스트 요약(DiagnosticSummaryLog)에 기록 (영상 파일 이름은 넣고, 폴더 경로·영상 내용은 넣지 않음)
/// 메타 줄과 끝 요약은 분석 계측(AnalysisTrace)에도 전달
class AnalysisDiagnosticsRecorder {
  AnalysisDiagnosticsRecorder({
    required String videoFileName,
    DateTime Function() readNow = DateTime.now,
  }) : _videoFileName = videoFileName,
       _readNow = readNow;

  final String _videoFileName;
  final DateTime Function() _readNow;
  final List<String> _metaLines = <String>[];
  final List<String> _rangeLines = <String>[];
  final List<AnalysisCandidateJudgement> _candidates =
      <AnalysisCandidateJudgement>[];
  // 후보 프레임 번호 계산용 (영상 정보를 읽기 전이면 null)
  double? _framesPerSecond;
  bool _isFinished = false;

  // 영상·소리·탐색 줄 다음에 구간 읽기 이상 줄
  List<String> get _contextLines => <String>[..._metaLines, ..._rangeLines];

  void _addMetaLine(String line) {
    _metaLines.add(line);
    AnalysisTrace.noted(line);
  }

  void recordVideoInfo(SwingVideoInfo videoInfo) {
    _framesPerSecond = videoInfo.framesPerSecond;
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
          ? '${AnalysisJudgement.soundLinePrefix}transients=$transientCount'
          : '${AnalysisJudgement.soundLinePrefix}none (silent or read failed)',
    );
  }

  /// 학습 모델 경로 끝의 히트맵 실행 장치 (실패로 CPU 로 돌아갔으면 CPU)
  void recordInferenceAccelerator(String acceleratorLabel) {
    _addMetaLine('${AnalysisJudgement.inferenceLinePrefix}$acceleratorLabel');
  }

  void recordFootRegion({required int windowCount, required int ballCount}) {
    _addMetaLine('foot region : windows=$windowCount vanished=$ballCount');
  }

  void recordZeroShot(String zeroShotLine) => _addMetaLine(zeroShotLine);

  // 끝낼 때 결과 줄에 덧붙일 기기 상태
  String? _deviceSummary;

  void recordDeviceStatus(String? deviceSummary) =>
      _deviceSummary = deviceSummary;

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
      LogValueSanitizer.sanitizeKeepingUnicode(
        'range skipped : frames=$firstFrameIndex-$lastFrameIndex'
        ' requested=$requestedCount read=$readCount retries=0'
        '${error == null ? ' reason=count mismatch' : ' reason=$error'}',
      ),
    );
  }

  /// 후보 한 건: 시각·프레임, 종류, 타구 모양, 단서별 점수, 추적, 건전성·방향, 판정 사유, 정지 물체 판정
  void recordCandidate(ImpactCandidate candidate, String decision) {
    _candidates.add(
      AnalysisCandidateJudgement.fromCandidate(
        candidate,
        decision: decision,
        framesPerSecond: _framesPerSecond,
      ),
    );
  }

  /// 성공 종료: 단계별 소요 시간·타구 수 포함, 판단값 기록
  void finishSuccess(AutoTrackResult autoTrackResult) {
    _finish(
      AnalysisJudgementOutcome.success,
      stageMilliseconds: autoTrackResult.stageMilliseconds,
      analysisResult: autoTrackResult,
    );
  }

  /// 취소 종료: 지금까지 모은 값으로 판단값 기록
  void finishCancelled() => _finish(AnalysisJudgementOutcome.cancelled);

  /// 실패 종료: 지금까지 모은 값 + 실패 원인으로 판단값 기록
  void finishFailed(Object error) =>
      _finish(AnalysisJudgementOutcome.failed, error: error);

  /// 판단값 > 최근 판단값(구조화) + 진단 요약(텍스트) + 분석 계측 (성공·실패·취소 공통, 한 번만)
  void _finish(
    AnalysisJudgementOutcome outcome, {
    Object? error,
    Map<String, int> stageMilliseconds = const <String, int>{},
    AutoTrackResult? analysisResult,
  }) {
    if (_isFinished) return;
    _isFinished = true;
    final AnalysisJudgement judgement = AnalysisJudgement(
      videoFileName: _videoFileName,
      recordedAt: _readNow(),
      outcome: outcome,
      errorDescription: error == null
          ? null
          : LogValueSanitizer.sanitizeKeepingUnicode(error),
      contextLines: List<String>.unmodifiable(_contextLines),
      candidates: List<AnalysisCandidateJudgement>.unmodifiable(_candidates),
      stageMilliseconds: Map<String, int>.unmodifiable(stageMilliseconds),
      confirmedShotCount: analysisResult?.confirmedShots.length,
      possibleShotCount: analysisResult?.possibleShots.length,
      deviceSummary: _deviceSummary,
    );
    final List<String> summaryLines = AnalysisJudgementFormatter.toSummaryLines(
      judgement,
    );
    AnalysisJudgementLog.record(judgement);
    DiagnosticSummaryLog.record(summaryLines);
    AnalysisTrace.analysisFinished((
      outcome: outcome.name,
      summaryLines: summaryLines,
      error: error,
      stackTrace: error is Error ? error.stackTrace : null,
      analysisResult: analysisResult,
    ));
  }
}
