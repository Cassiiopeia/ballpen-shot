import 'analysis_candidate_judgement.dart';
import 'judgement_json_values.dart';

export 'analysis_candidate_judgement.dart';

/// 분석 끝 상태: success 끝남, failed 실패, cancelled 취소
enum AnalysisJudgementOutcome { success, failed, cancelled }

/// 분석 한 건의 판단값: 영상 이름, 끝 상태·오류, 영상·소리·탐색 줄, 후보별 판단값, 단계별 시간, 타구 수, 기기 상태
/// 샷 폴더 <샷id>.analysis.json 원본 (색인 index.json 과 별개, 형식이 바뀌면 formatVersion 올림)
class AnalysisJudgement {
  const AnalysisJudgement({
    required this.videoFileName,
    required this.recordedAt,
    required this.outcome,
    this.errorDescription,
    this.contextLines = const <String>[],
    this.candidates = const <AnalysisCandidateJudgement>[],
    this.stageMilliseconds = const <String, int>{},
    this.confirmedShotCount,
    this.possibleShotCount,
    this.deviceSummary,
  });

  // 저장 형식 판 (1: 첫 판)
  static const int currentFormatVersion = 1;
  // 소리 줄 머리글: "sound : transients=4" (AnalysisDiagnosticsRecorder 가 이 머리글로 기록)
  static const String soundLinePrefix = 'sound : ';
  // 추론 줄 머리글: "inference : CoreML" (학습 모델 경로 분석 끝의 히트맵 실행 장치, #320)
  static const String inferenceLinePrefix = 'inference : ';

  // 분석한 영상 파일 이름 (샷은 "<샷id>.mp4", 폴더 경로 없음)
  final String videoFileName;
  final DateTime recordedAt;
  final AnalysisJudgementOutcome outcome;
  // 실패 원인 한 줄 (성공·취소는 null)
  final String? errorDescription;
  // 영상 정보·소리·발밑 영역·거친 탐색·구간 읽기 이상 줄 (기록 순)
  final List<String> contextLines;
  final List<AnalysisCandidateJudgement> candidates;
  // 단계 이름 > 걸린 시간 (ms, 성공만)
  final Map<String, int> stageMilliseconds;
  // 확정·후보 타구 수 (성공만, 그 외 null)
  final int? confirmedShotCount;
  final int? possibleShotCount;
  // 분석하는 동안의 발열·배터리 온도·CPU 시간 한 줄 (옛 기록·읽지 못하면 null)
  final String? deviceSummary;

  /// 소리 줄 (기록 없으면 null)
  String? get soundLine {
    for (final String line in contextLines) {
      if (line.startsWith(soundLinePrefix)) return line;
    }
    return null;
  }

  /// 히트맵 실행 장치 이름 (학습 모델 경로를 안 탔으면 null)
  String? get inferenceAcceleratorLabel {
    for (final String line in contextLines) {
      if (line.startsWith(inferenceLinePrefix)) {
        return line.substring(inferenceLinePrefix.length);
      }
    }
    return null;
  }

  // JSON 키
  static const String _formatVersionKey = 'formatVersion';
  static const String _videoFileNameKey = 'videoFileName';
  static const String _judgedAtKey = 'judgedAt';
  static const String _outcomeKey = 'outcome';
  static const String _errorKey = 'error';
  static const String _contextLinesKey = 'contextLines';
  static const String _candidatesKey = 'candidates';
  static const String _stageMillisecondsKey = 'stageMilliseconds';
  static const String _confirmedCountKey = 'confirmedCount';
  static const String _possibleCountKey = 'possibleCount';
  static const String _deviceSummaryKey = 'deviceSummary';

  Map<String, Object?> toJson() => <String, Object?>{
    _formatVersionKey: currentFormatVersion,
    _videoFileNameKey: videoFileName,
    _judgedAtKey: recordedAt.toIso8601String(),
    _outcomeKey: outcome.name,
    _errorKey: errorDescription,
    _contextLinesKey: contextLines,
    _candidatesKey: <Map<String, Object?>>[
      for (final AnalysisCandidateJudgement candidate in candidates)
        candidate.toJson(),
    ],
    _stageMillisecondsKey: stageMilliseconds,
    _confirmedCountKey: confirmedShotCount,
    _possibleCountKey: possibleShotCount,
    _deviceSummaryKey: deviceSummary,
  };

  /// JSON > 판단값 (끝 상태·기록 시각을 읽을 수 없으면 null, 그 외 빠진 값은 기본값, 깨진 후보는 버림)
  static AnalysisJudgement? fromJson(Object? json) {
    if (json is! Map) return null;
    final AnalysisJudgementOutcome? outcome = _readOutcome(json[_outcomeKey]);
    final DateTime? recordedAt = DateTime.tryParse(
      JudgementJsonValues.readString(json[_judgedAtKey]) ?? '',
    );
    if (outcome == null || recordedAt == null) return null;
    final Object? candidateValues = json[_candidatesKey];
    return AnalysisJudgement(
      videoFileName:
          JudgementJsonValues.readString(json[_videoFileNameKey]) ?? '',
      recordedAt: recordedAt,
      outcome: outcome,
      errorDescription: JudgementJsonValues.readString(json[_errorKey]),
      contextLines: JudgementJsonValues.readStringList(json[_contextLinesKey]),
      candidates: List<AnalysisCandidateJudgement>.unmodifiable(
        <AnalysisCandidateJudgement>[
          if (candidateValues is List)
            for (final Object? candidateValue in candidateValues)
              ?AnalysisCandidateJudgement.fromJson(candidateValue),
        ],
      ),
      stageMilliseconds: JudgementJsonValues.readIntMap(
        json[_stageMillisecondsKey],
      ),
      confirmedShotCount: JudgementJsonValues.readInt(json[_confirmedCountKey]),
      possibleShotCount: JudgementJsonValues.readInt(json[_possibleCountKey]),
      deviceSummary: JudgementJsonValues.readString(json[_deviceSummaryKey]),
    );
  }

  static AnalysisJudgementOutcome? _readOutcome(Object? outcomeValue) {
    for (final AnalysisJudgementOutcome outcome
        in AnalysisJudgementOutcome.values) {
      if (outcome.name == outcomeValue) return outcome;
    }
    return null;
  }
}
