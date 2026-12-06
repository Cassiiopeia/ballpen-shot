import 'dart:async';

import 'package:flutter/foundation.dart';

/// 편집 화면 겹침 표시 상태: 위 줄·스크럽 줄 자동 숨김, 몰입 보기(모든 겹침 숨김)
/// 자동 숨김: 첫 터치 뒤부터, 손 뗀 뒤 hideDelay 지나면 (canAutoHide가 false면 그대로)
class EditorChromeVisibility extends ChangeNotifier {
  EditorChromeVisibility({required this.hideDelay, required this.canAutoHide});

  final Duration hideDelay;
  // 숨겨도 되는 상황인지 (예: 재생 중이거나 옵션 시트가 닫혀 있음)
  final bool Function() canAutoHide;

  bool _isChromeVisible = true;
  bool _isImmersive = false;
  Timer? _hideTimer;

  bool get isChromeVisible => _isChromeVisible && !_isImmersive;
  bool get isImmersive => _isImmersive;

  /// 터치마다: 숨김 타이머 다시 시작
  void restartAutoHide() {
    _hideTimer?.cancel();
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
