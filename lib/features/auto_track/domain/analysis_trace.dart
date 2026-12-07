/// 진행 신호 한 번 (계측용): 단계 이름, 진행률 0..1, 남은 시간(모르면 null), 작업 구간의 끝난·계획 작업량
typedef AnalysisTraceProgress = ({
  String stageName,
  double fraction,
  int? remainingMilliseconds,
  int completedUnits,
  int plannedUnits,
});

/// 분석 끝 (계측용): outcome success·cancelled·failed, 요약 줄, 실패 원인·스택, 성공 결과
typedef AnalysisTraceOutcome = ({
  String outcome,
  List<String> summaryLines,
  Object? error,
  StackTrace? stackTrace,
  // 성공 시 AutoTrackResult (domain 은 application 타입을 모름), 그 외 null
  Object? analysisResult,
});

/// 분석 계측 받는 쪽: 단계 시작·끝, 진행 신호, 작업 시간, 횟수, 메모 줄, 분석 끝
abstract interface class AnalysisTraceListener {
  void onStageStarted(String stageName);

  void onStageFinished(String stageName, int elapsedMilliseconds);

  void onProgress(AnalysisTraceProgress progress);

  /// 작업 1건 시간: 네이티브 프레임 읽기 묶음, 디코드, 추론, isolate 작업 (itemCount = 프레임 장수 등)
  void onWorkTimed(String workName, int elapsedMicroseconds, int itemCount);

  void onCounted(String counterName, int amount);

  void onNoted(String line);

  void onAnalysisFinished(AnalysisTraceOutcome outcome);
}

/// 분석 계측 지점: 받는 쪽이 연결됐을 때만 전달, 없으면 아무 일도 안 함 (정식 빌드는 연결 코드가 빠져 항상 없음)
/// 받는 쪽 예외는 삼킴 (계측이 분석을 멈추거나 결과를 바꾸지 않음)
abstract final class AnalysisTrace {
  static AnalysisTraceListener? listener;

  // 프레임 읽기(디코더) 메모 줄 머리글: "frame reader : thumbnail fallback : 사유" (현장 피드백이 이 머리글로 디코더 기록을 골라냄)
  static const String frameReaderNotePrefix = 'frame reader : ';

  static bool get isListening => listener != null;

  static void stageStarted(String stageName) => _notify(
    (AnalysisTraceListener target) => target.onStageStarted(stageName),
  );

  static void stageFinished(String stageName, int elapsedMilliseconds) =>
      _notify(
        (AnalysisTraceListener target) =>
            target.onStageFinished(stageName, elapsedMilliseconds),
      );

  static void progress(AnalysisTraceProgress progress) =>
      _notify((AnalysisTraceListener target) => target.onProgress(progress));

  static void counted(String counterName, [int amount = 1]) => _notify(
    (AnalysisTraceListener target) => target.onCounted(counterName, amount),
  );

  static void noted(String line) =>
      _notify((AnalysisTraceListener target) => target.onNoted(line));

  static void analysisFinished(AnalysisTraceOutcome outcome) => _notify(
    (AnalysisTraceListener target) => target.onAnalysisFinished(outcome),
  );

  /// 작업 하나 시간 재기 (받는 쪽이 없으면 시계·감싸기 없이 그대로 실행, 결과·예외는 그대로 전달)
  static Future<T> timeWork<T>(
    String workName,
    Future<T> Function() runWork, {
    int itemCount = 1,
  }) {
    if (listener == null) return runWork();
    return _timeListenedWork(workName, runWork, itemCount);
  }

  static Future<T> _timeListenedWork<T>(
    String workName,
    Future<T> Function() runWork,
    int itemCount,
  ) async {
    final Stopwatch workWatch = Stopwatch()..start();
    try {
      return await runWork();
    } finally {
      final int elapsedMicroseconds = workWatch.elapsedMicroseconds;
      _notify(
        (AnalysisTraceListener target) =>
            target.onWorkTimed(workName, elapsedMicroseconds, itemCount),
      );
    }
  }

  static void _notify(void Function(AnalysisTraceListener target) deliver) {
    final AnalysisTraceListener? target = listener;
    if (target == null) return;
    try {
      deliver(target);
    } catch (_) {
      // 계측 실패는 분석에 영향 없음
    }
  }
}
