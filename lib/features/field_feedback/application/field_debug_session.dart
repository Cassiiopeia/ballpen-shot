import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/field_feedback/application/analysis_work_metrics.dart';

/// 분석 한 번의 현장 디버그 기록: 시작 정보, 전체 사건(시각 ms 포함), 단계 구간, 단계 내부 지표, 끝 결과
/// 사건 목록은 상한까지만 (넘은 수는 droppedEventCount)
class FieldDebugSession {
  FieldDebugSession({
    required this.localSessionId,
    required this.videoPath,
    required this.modeName,
    required this.startedAt,
  });

  // 사건 기록 상한 (진행 신호가 많은 긴 영상에서도 묶음 크기 유지)
  static const int maximumEventCount = 20000;

  final String localSessionId;
  // 원본 영상 경로 (묶음 업로드 때 같은 영상인지 찾는 열쇠, 서버로는 파일 이름만)
  final String videoPath;
  // 분석 방식: quickest, fast, best
  final String modeName;
  final DateTime startedAt;
  final Stopwatch _clock = Stopwatch()..start();
  final List<Map<String, Object?>> _events = <Map<String, Object?>>[];
  final List<Map<String, Object?>> _stageSpans = <Map<String, Object?>>[];
  final List<String> _notes = <String>[];
  // 단계 이름 > 누적 ms (AutoTrackRun.stageMilliseconds 와 같은 집계)
  final Map<String, int> stageMilliseconds = <String, int>{};
  // 멈춤 사건 (stall)
  final List<Map<String, Object?>> stalls = <Map<String, Object?>>[];
  final AnalysisWorkMetrics metrics = AnalysisWorkMetrics();
  int droppedEventCount = 0;
  // 끝: success·cancelled·failed·abandoned (끝나기 전 null)
  String? outcome;
  List<String> summaryLines = const <String>[];
  String? errorText;
  String? stackTraceText;
  // 분석이 낸 결과 (성공일 때만, 편집기에 적용한 뒤에도 그대로 남음)
  AutoTrackResult? analysisResult;
  // 기기·앱·영상 정보 (비동기로 채움, 못 읽은 값은 빠짐)
  Map<String, Object?> device = const <String, Object?>{};
  Map<String, Object?> app = const <String, Object?>{};
  Map<String, Object?> videoMeta = const <String, Object?>{};
  // 메모리 예산 (#223): 선택 등급, 예산 MB, 메모리 경고 횟수, 등급 변경 이력 (예산 관리 없이 돈 분석은 null)
  Map<String, Object?>? memoryBudget;

  bool get isFinished => outcome != null;

  /// 분석 시작 뒤 지난 ms (모든 사건의 시각 기준)
  int get elapsedMilliseconds => _clock.elapsedMilliseconds;

  /// 사건 1건 추가 (t = 시작 뒤 ms), 상한을 넘으면 개수만 셈
  Map<String, Object?> addEvent(String type, [Map<String, Object?>? fields]) {
    final Map<String, Object?> event = <String, Object?>{
      't': elapsedMilliseconds,
      'type': type,
      ...?fields,
    };
    if (_events.length < maximumEventCount) {
      _events.add(event);
    } else {
      droppedEventCount++;
    }
    return event;
  }

  void addStageSpan(String stageName, int elapsedMilliseconds) {
    stageMilliseconds[stageName] =
        (stageMilliseconds[stageName] ?? 0) + elapsedMilliseconds;
    _stageSpans.add(<String, Object?>{
      'stage': stageName,
      'startMs': this.elapsedMilliseconds - elapsedMilliseconds,
      'endMs': this.elapsedMilliseconds,
    });
  }

  void addNote(String line) => _notes.add(line);

  /// 시작 뒤 ms > 기기 시각 (ISO 8601)
  String toDeviceTime(int elapsedMilliseconds) => startedAt
      .add(Duration(milliseconds: elapsedMilliseconds))
      .toIso8601String();

  void finish({
    required String outcome,
    List<String> summaryLines = const <String>[],
    Object? error,
    StackTrace? stackTrace,
    AutoTrackResult? analysisResult,
  }) {
    if (isFinished) return;
    this.analysisResult = analysisResult;
    this.outcome = outcome;
    this.summaryLines = summaryLines;
    errorText = error?.toString();
    stackTraceText = stackTrace?.toString();
    _clock.stop();
  }

  /// 세션 생성 요청 본문 (서버 계약: device, app, video_meta, mode)
  Map<String, Object?> toSessionStartJson() => <String, Object?>{
    'device': device,
    'app': app,
    'video_meta': videoMeta,
    'mode': modeName,
    'local_session_id': localSessionId,
    'started_at': startedAt.toIso8601String(),
  };

  /// 최근 분석 요약 (보관 파일·묶음 lastAnalysis 용): 영상 파일 이름, 방식, 경과, 끝(진행 중이면 null), 단계 시간, 프레임 읽기 지표, 메모리 예산
  /// savedAt: 요약을 만든 기기 시각 (직전 프로세스 요약이면 마지막 저장 시각 = 끊기기 직전 근처)
  Map<String, Object?> toLastAnalysisJson({required DateTime savedAt}) =>
      <String, Object?>{
        'local_session_id': localSessionId,
        'videoFileName': videoPath.split(RegExp(r'[\\/]')).last,
        'mode': modeName,
        'started_at': startedAt.toIso8601String(),
        'savedAt': savedAt.toIso8601String(),
        'outcome': outcome,
        'totalMs': elapsedMilliseconds,
        'stageMilliseconds': stageMilliseconds,
        'error': errorText,
        'frameReader': metrics.frameReaderSummary,
        'frameCacheHitRate': metrics.frameCacheHitRate,
        'memoryBudget': memoryBudget,
      };

  /// debug.json 분석 부분: 시작 정보 + 단계 시간 + 멈춤 + 지표 + 메모리 예산 + 결과 요약 + 사건 전체 (서버 요약은 stageMilliseconds·totalMs·stalls·error 를 읽음)
  Map<String, Object?> toDebugJson() => <String, Object?>{
    ...toSessionStartJson(),
    'outcome': outcome,
    'totalMs': elapsedMilliseconds,
    'stageMilliseconds': stageMilliseconds,
    'stalls': stalls,
    'error': errorText,
    'stackTrace': stackTraceText,
    'stageSpans': _stageSpans,
    'notes': _notes,
    'metrics': metrics.toJson(),
    'memoryBudget': memoryBudget,
    'summaryLines': summaryLines,
    'events': _events,
    'droppedEventCount': droppedEventCount,
  };
}
