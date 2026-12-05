/// 보내지 못한 세션 한 건: 로컬 id, 세션 생성 본문, 서버 세션 id(아직 못 만들었으면 null), 못 보낸 사건
class FieldFeedbackOutboxEntry {
  FieldFeedbackOutboxEntry({
    required this.localSessionId,
    required this.sessionStart,
    this.serverSessionId,
    List<Map<String, Object?>>? pendingEvents,
  }) : pendingEvents = pendingEvents ?? <Map<String, Object?>>[];

  // 쌓아 두는 사건 상한 (오래 끊겨도 파일이 커지지 않게, 넘으면 오래된 것부터 버림)
  static const int maximumPendingEvents = 5000;

  final String localSessionId;
  final Map<String, Object?> sessionStart;
  String? serverSessionId;
  final List<Map<String, Object?>> pendingEvents;

  void addEvent(Map<String, Object?> event) {
    pendingEvents.add(event);
    if (pendingEvents.length > maximumPendingEvents) pendingEvents.removeAt(0);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'localSessionId': localSessionId,
    'sessionStart': sessionStart,
    'serverSessionId': serverSessionId,
    'pendingEvents': pendingEvents,
  };

  /// 저장 파일 > 항목 (모양이 다르면 null)
  static FieldFeedbackOutboxEntry? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final Object? localSessionId = json['localSessionId'];
    final Object? sessionStart = json['sessionStart'];
    final Object? serverSessionId = json['serverSessionId'];
    final Object? pendingEvents = json['pendingEvents'];
    if (localSessionId is! String || sessionStart is! Map<String, Object?>) {
      return null;
    }
    return FieldFeedbackOutboxEntry(
      localSessionId: localSessionId,
      sessionStart: sessionStart,
      serverSessionId: serverSessionId is String ? serverSessionId : null,
      pendingEvents: <Map<String, Object?>>[
        if (pendingEvents is List<Object?>)
          for (final Object? event in pendingEvents)
            if (event is Map<String, Object?>) event,
      ],
    );
  }
}

/// 못 보낸 세션 보관소 (앱 안 파일): 전부 읽기, 저장(덮어씀), 지우기
abstract interface class FieldFeedbackOutboxStore {
  Future<List<FieldFeedbackOutboxEntry>> readAll();

  Future<void> save(FieldFeedbackOutboxEntry entry);

  Future<void> remove(String localSessionId);
}
