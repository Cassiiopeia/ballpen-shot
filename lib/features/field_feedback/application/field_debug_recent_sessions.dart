import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';

/// 최근 분석 세션 목록: 묶음 업로드 때 같은 영상 세션 찾기, 상한을 넘으면 오래된 것부터 버림
class FieldDebugRecentSessions {
  // 남기는 최근 세션 수
  static const int capacity = 5;

  final List<FieldDebugSession> _sessions = <FieldDebugSession>[];

  /// 가장 최근에 시작한 세션 (영상 무관, 없으면 null)
  FieldDebugSession? get latest => _sessions.lastOrNull;

  void add(FieldDebugSession session) {
    _sessions.add(session);
    while (_sessions.length > capacity) {
      _sessions.removeAt(0);
    }
  }

  /// 같은 영상의 최근 세션 (없으면 null)
  FieldDebugSession? findByVideoPath(String videoPath) {
    for (final FieldDebugSession session in _sessions.reversed) {
      if (session.videoPath == videoPath) return session;
    }
    return null;
  }
}
