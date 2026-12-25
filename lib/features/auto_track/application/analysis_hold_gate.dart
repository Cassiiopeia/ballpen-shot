import 'dart:async';

/// 분석을 메모리에 둔 채 잠깐 세우는 문: 세움 > 다음 읽기 전에 대기 > 풀면 그 자리부터 (#556)
class AnalysisHoldGate {
  Completer<void>? _releaseSignal;
  bool _hasBeenHeld = false;

  bool get isHeld => _releaseSignal != null;

  /// 한 번이라도 세운 적 있는지 (걸린 시간에 대기 시간이 섞임)
  bool get hasBeenHeld => _hasBeenHeld;

  void hold() {
    _hasBeenHeld = true;
    _releaseSignal ??= Completer<void>();
  }

  void release() {
    _releaseSignal?.complete();
    _releaseSignal = null;
  }

  Future<void> waitUntilReleased() =>
      _releaseSignal?.future ?? Future<void>.value();
}
