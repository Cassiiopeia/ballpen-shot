import 'dart:async';

import 'package:flutter/foundation.dart';

/// 편집 화면 겹침 표시 상태: 위 줄 자동 숨김(아래 타임라인·도크는 대상 아님), 몰입 보기(모든 겹침 숨김)
/// 자동 숨김: 첫 터치 뒤부터, 손 뗀 뒤 hideDelay 지나면 (canAutoHide가 false면 그대로)
class EditorChromeVisibility extends ChangeNotifier {
  EditorChromeVisibility({required this.hideDelay, required this.canAutoHide});

  final Duration hideDelay;
  // 숨겨도 되는 상황인지 (예: 재생 중이거나 옵션 시트가 닫혀 있음)
  final bool Function() canAutoHide;

  bool _isChromeVisible = true;
  bool _isImmersive = false;
  Timer? _hideTimer;
  // 화면에 닿아 있는 손가락 수 (0보다 크면 스크럽·프레임 이동 중이라 숨기지 않음)
  int _touchingPointerCount = 0;

  bool get isChromeVisible => _isChromeVisible && !_isImmersive;
  bool get isImmersive => _isImmersive;

  /// 손가락 닿음: 숨김 타이머 멈춤
  void onTouchStarted() {
    _touchingPointerCount++;
    _hideTimer?.cancel();
  }

  /// 손가락 뗌(취소 포함): 모두 떼면 숨김 타이머 다시 시작
  void onTouchEnded() {
    if (_touchingPointerCount > 0) _touchingPointerCount--;
    if (_touchingPointerCount == 0) restartAutoHide();
  }

  /// 숨김 타이머 다시 시작 (닿아 있는 동안은 손 뗄 때로 미룸)
  void restartAutoHide() {
    _hideTimer?.cancel();
    if (_touchingPointerCount > 0) return;
    _hideTimer = Timer(hideDelay, _hideIfAllowed);
  }

  void showChrome() {
    restartAutoHide();
    if (_isChromeVisible && !_isImmersive) return;
    _isChromeVisible = true;
    _isImmersive = false;
    notifyListeners();
  }

  void toggleImmersive() {
    _isImmersive = !_isImmersive;
    if (!_isImmersive) _isChromeVisible = true;
    notifyListeners();
    restartAutoHide();
  }

  void _hideIfAllowed() {
    if (!_isChromeVisible || !canAutoHide()) return;
    _isChromeVisible = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }
}
