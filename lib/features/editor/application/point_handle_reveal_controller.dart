import 'dart:async';

import 'package:flutter/foundation.dart';

/// 점 손잡이 노출: 평소 숨김, 편집 동작 시 잠시 표시 후 자동 숨김, 디버그 모드는 상시 표시 (#58)
/// value: 지금 손잡이를 보여 주는지 (끌기 중에는 숨기지 않음)
class PointHandleRevealController extends ValueNotifier<bool> {
  PointHandleRevealController({this.revealDuration = defaultRevealDuration})
    : super(false);

  // 마지막 편집 동작 후 손잡이를 보여 주는 시간
  static const Duration defaultRevealDuration = Duration(seconds: 4);

  final Duration revealDuration;
  Timer? _hideTimer;
  bool _isAlwaysVisible = false;
  bool _isRevealed = false;
  bool _isHolding = false;

  /// 디버그 모드: 켜면 상시 표시
  set isAlwaysVisible(bool isAlwaysVisible) {
    _isAlwaysVisible = isAlwaysVisible;
    _publish();
  }

  /// 편집 동작 시작·반복: 표시 + 숨김 시간 다시 셈
  void reveal() {
    _isRevealed = true;
    _restartHideTimer();
    _publish();
  }

  /// 끌기 시작: 끌기가 끝날 때까지 숨기지 않음
  void hold() {
    _isHolding = true;
    _hideTimer?.cancel();
    reveal();
  }

  /// 끌기 끝: 숨김 시간 다시 셈
  void release() {
    if (!_isHolding) return;
    _isHolding = false;
    reveal();
  }

  void _restartHideTimer() {
    _hideTimer?.cancel();
    if (_isHolding) return;
    _hideTimer = Timer(revealDuration, () {
      _isRevealed = false;
      _publish();
    });
  }

  void _publish() => value = _isAlwaysVisible || _isRevealed;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }
}
