import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';

final activeEditorPlaybackProvider = Provider<ActiveEditorPlayback>(
  (Ref ref) => ActiveEditorPlayback(),
);

/// 지금 열린 편집 화면의 재생 조작: 화면 밖(개발자 도구 재생 위치 지정)에서 읽기
/// 편집 화면이 열 때 연결 > 닫을 때 해제, 상태 알림 없음 (누르는 순간 읽어 씀)
class ActiveEditorPlayback {
  EditorPlayback? _playback;

  /// 열린 편집 화면 재생 조작 (편집 화면이 없으면 null)
  EditorPlayback? get current => _playback;

  void attach(EditorPlayback playback) => _playback = playback;

  /// 연결한 그 화면이 닫힐 때만 해제 (새 편집 화면이 먼저 연결했으면 그대로)
  void detach(EditorPlayback playback) {
    if (identical(_playback, playback)) _playback = null;
  }
}
