import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 빈 홈의 긴 장면을 앱 실행당 한 번만 재생하기 위한 기억 (화면을 다시 만들어도 유지)
final homeTeeStoryMemoryProvider = Provider<HomeTeeStoryMemory>(
  (Ref ref) => HomeTeeStoryMemory(),
);

class HomeTeeStoryMemory {
  bool _hasPlayed = false;

  /// 처음 한 번만 true (부르는 순간 재생한 것으로 기억)
  bool takeFirstPlay() {
    if (_hasPlayed) return false;
    _hasPlayed = true;
    return true;
  }
}
