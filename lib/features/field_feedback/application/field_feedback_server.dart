/// 묶음 업로드 결과: 이슈 주소(서버가 이슈를 만들지 않으면 null), 이슈 상태(created·exists·disabled·failed)
typedef FieldFeedbackBundleReceipt = ({String? issueUrl, String? issueStatus});

/// 묶음 업로드 파일 3개: 원본 영상 경로, debug.json·note.json 바이트
typedef FieldFeedbackBundle = ({
  String videoPath,
  List<int> debugJsonBytes,
  List<int> noteJsonBytes,
});

/// 현장 피드백 서버 계약 (테스트 빌드 전용): 세션 생성, 진행 사건 묶음, 묶음 업로드
/// 실패는 예외로 던짐 (부르는 쪽이 쌓아 두고 다시 보냄)
abstract interface class FieldFeedbackServer {
  /// POST /v1/sessions {device, app, video_meta, mode} > session_id
  Future<String> createSession(Map<String, Object?> sessionStart);

  /// POST /v1/sessions/{id}/events (ndjson, 줄마다 사건 1건)
  Future<void> postEvents(String sessionId, List<Map<String, Object?>> events);

  /// POST /v1/sessions/{id}/bundle multipart(video, debug, note) > 이슈 주소
  /// onProgress: 보낸 비율 0..1
  Future<FieldFeedbackBundleReceipt> uploadBundle(
    String sessionId,
    FieldFeedbackBundle bundle, {
    required void Function(double sentFraction) onProgress,
  });
}

/// 서버가 거절함 (상태 코드 포함, 4xx 는 다시 보내도 같은 결과일 수 있음)
class FieldFeedbackRejectedException implements Exception {
  const FieldFeedbackRejectedException(this.statusCode, this.path);

  final int statusCode;
  final String path;

  @override
  String toString() => 'FieldFeedbackRejectedException: $statusCode $path';
}
