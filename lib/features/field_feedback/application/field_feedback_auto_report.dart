/// 자동 전송 종류 2개: crash 직전 프로세스 비정상 종료, failure 분석 실패 (서버 세션 kind 이름, 계약 field_feedback_contract.json acceptedKinds)
enum FieldFeedbackAutoReportKind {
  crash('auto_crash'),
  failure('auto_failure');

  const FieldFeedbackAutoReportKind(this.serverKindName);

  final String serverKindName;
}

/// 자동 전송 한 건: 종류, 같은 사건 판별 열쇠, 세션 생성 본문, debug.json·note.json 내용, 만든 시각
/// 못 보낸 건은 그대로 저장했다가 다음 실행에서 다시 보냄 (영상은 담지 않음)
class FieldFeedbackAutoReport {
  const FieldFeedbackAutoReport({
    required this.kind,
    required this.eventKey,
    required this.sessionStart,
    required this.debugJson,
    required this.noteJson,
    required this.createdAt,
  });

  final FieldFeedbackAutoReportKind kind;
  // 같은 사건이면 같은 값 (예: crash:<직전 프로세스 지문>, failure:<분석 세션 id>)
  final String eventKey;
  final Map<String, Object?> sessionStart;
  final Map<String, Object?> debugJson;
  final Map<String, Object?> noteJson;
  final DateTime createdAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'eventKey': eventKey,
    'sessionStart': sessionStart,
    'debugJson': debugJson,
    'noteJson': noteJson,
    'createdAt': createdAt.toIso8601String(),
  };

  /// 저장 파일 > 한 건 (모양이 다르면 null)
  static FieldFeedbackAutoReport? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final FieldFeedbackAutoReportKind? kind = FieldFeedbackAutoReportKind.values
        .where(
          (FieldFeedbackAutoReportKind value) => value.name == json['kind'],
        )
        .firstOrNull;
    final Object? eventKey = json['eventKey'];
    final Object? sessionStart = json['sessionStart'];
    final Object? debugJson = json['debugJson'];
    final Object? noteJson = json['noteJson'];
    final DateTime? createdAt = DateTime.tryParse('${json['createdAt']}');
    if (kind == null ||
        eventKey is! String ||
        sessionStart is! Map<String, Object?> ||
        debugJson is! Map<String, Object?> ||
        noteJson is! Map<String, Object?> ||
        createdAt == null) {
      return null;
    }
    return FieldFeedbackAutoReport(
      kind: kind,
      eventKey: eventKey,
      sessionStart: sessionStart,
      debugJson: debugJson,
      noteJson: noteJson,
      createdAt: createdAt,
    );
  }
}

/// 자동 전송 보관소 (앱 안 파일): 못 보낸 건 목록, 보낸 사건 열쇠 목록
abstract interface class FieldFeedbackAutoReportStore {
  Future<List<FieldFeedbackAutoReport>> readPending();

  /// 같은 열쇠면 덮어씀
  Future<void> savePending(FieldFeedbackAutoReport report);

  Future<void> removePending(String eventKey);

  Future<Set<String>> readSentEventKeys();

  Future<void> addSentEventKey(String eventKey);
}
