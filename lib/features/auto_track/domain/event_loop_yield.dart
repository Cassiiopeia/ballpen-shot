/// 긴 동기 계산 사이에 화면·터치에 차례 넘기기 (#661)
/// 이미 끝난 값을 await 하면 microtask 로만 이어져 event loop 가 막힘 > Timer 한 번으로 풀어 줌
class EventLoopYield {
  EventLoopYield();

  // 쉬지 않고 계산하는 상한 (60Hz 한 프레임의 절반)
  static const int busyLimitMilliseconds = 8;

  final Stopwatch _sinceYield = Stopwatch()..start();

  /// 마지막으로 넘긴 뒤 상한이 지났을 때만 넘김
  Future<void> yieldIfBusy() async {
    if (_sinceYield.elapsedMilliseconds < busyLimitMilliseconds) return;
    await Future<void>.delayed(Duration.zero);
    _sinceYield.reset();
  }
}
