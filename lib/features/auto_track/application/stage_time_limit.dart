/// 선택 단계 시간 상한을 넘음 (그 단계만 건너뛰고 기존 결과 유지)
class StageTimeLimitExceededException implements Exception {
  const StageTimeLimitExceededException(this.elapsed);

  final Duration elapsed;

  @override
  String toString() => 'stage time limit exceeded after ${elapsed.inSeconds}s';
}

/// 선택 단계 시간 상한 (#281): 시작부터 재는 시계, 묶음 읽기 사이마다 확인 > 넘으면 예외
class StageTimeLimit {
  StageTimeLimit(this.limit) : _watch = Stopwatch()..start();

  final Duration limit;
  final Stopwatch _watch;

  Duration get elapsed => _watch.elapsed;

  bool get isExceeded => _watch.elapsed > limit;

  /// 상한을 넘었으면 StageTimeLimitExceededException
  void throwIfExceeded() {
    if (isExceeded) throw StageTimeLimitExceededException(_watch.elapsed);
  }
}
