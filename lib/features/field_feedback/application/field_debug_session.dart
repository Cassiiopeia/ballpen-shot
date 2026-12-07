import 'package:ballpen_shot/core/lifecycle/app_foreground_state.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/field_feedback/application/analysis_work_metrics.dart';

/// 실시간 사건 전달: 세션, 작은 사건, 바로 보낼지 (단계 바뀜·멈춤·끝)
typedef FieldDebugLiveEventSink =
    void Function(
      FieldDebugSession session,
      Map<String, Object?> liveEvent, {
      required bool isUrgent,
    });

/// 분석 한 번의 현장 디버그 기록: 시작 정보, 전체 사건(시각 ms 포함), 단계 구간, 단계 내부 지표, 끝 결과, 실패 진단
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
  // 실패 진단에 넣는 최근 디코더 메모 수
  static const int maximumDecoderNoteCount = 10;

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
  // 분석 중 마지막 앱 상태 전환 이름 (paused 등, 전환 없으면 null): 프로세스가 꺼진 뒤 직전 요약에서 읽음
  String? lastLifecycleStateName;
  // 실패 순간 앱 상태 (실패로 끝나지 않았으면 null)
  AppLifecycleSnapshot? failureAppState;
  // 앱 밖 이어 가기 {mode: continued·limited·unavailable, reason: 못 이어 가는 사유} (#281, 모르면 null)
  Map<String, Object?>? continuation;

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

  /// 최근 디코더 메모 (프레임 읽기 대체·백그라운드 멈춤·재개, 최근 10줄)
  List<String> get decoderNotes {
    final List<String> frameReaderNotes = <String>[
      for (final String note in _notes)
        if (note.startsWith(AnalysisTrace.frameReaderNotePrefix)) note,
    ];
    return frameReaderNotes.length <= maximumDecoderNoteCount
        ? frameReaderNotes
        : frameReaderNotes.sublist(
            frameReaderNotes.length - maximumDecoderNoteCount,
          );
  }

  /// 실패 진단 (#247): 실패 순간 앞·뒤 화면, 마지막 앱 상태 전환, 최근 디코더 메모, 앱 밖 이어 가기 (#281)
  Map<String, Object?> get failureDiagnosticsJson => <String, Object?>{
    'appStateAtFailure': switch (failureAppState) {
      final AppLifecycleSnapshot appState => <String, Object?>{
        'isForeground': appState.isForeground,
        'state': appState.stateName,
      },
      null => null,
    },
    'lastLifecycleState': lastLifecycleStateName,
    'decoderNotes': decoderNotes,
    'continuation': continuation,
  };

  /// 시작 뒤 ms > 기기 시각 (ISO 8601)
  String toDeviceTime(int elapsedMilliseconds) => startedAt
      .add(Duration(milliseconds: elapsedMilliseconds))
      .toIso8601String();

  /// 끝 기록 (appState: 실패 순간 앱 상태, 실패가 아니면 null)
  void finish({
    required String outcome,
    List<String> summaryLines = const <String>[],
    Object? error,
    StackTrace? stackTrace,
    AutoTrackResult? analysisResult,
    AppLifecycleSnapshot? appState,
  }) {
    if (isFinished) return;
    this.analysisResult = analysisResult;
    failureAppState = appState;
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

  /// 최근 분석 요약 (보관 파일·묶음 lastAnalysis 용): 영상 파일 이름, 방식, 경과, 끝(진행 중이면 null), 단계 시간, 프레임 읽기 지표, 메모리 예산, 실패 진단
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
        ...failureDiagnosticsJson,
      };

  /// debug.json 분석 부분: 시작 정보 + 단계 시간 + 멈춤 + 지표 + 메모리 예산 + 실패 진단 + 결과 요약 + 사건 전체 (서버 요약은 stageMilliseconds·totalMs·stalls·error 를 읽음)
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
    ...failureDiagnosticsJson,
    'summaryLines': summaryLines,
    'events': _events,
    'droppedEventCount': droppedEventCount,
  };
}
