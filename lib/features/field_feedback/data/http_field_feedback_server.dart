import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

/// 현장 피드백 서버 HTTP 구현 (dart:io HttpClient): Bearer 토큰, 요청별 시간 제한
/// 묶음은 multipart 를 직접 조립해 영상 파일을 흘려 보내며 보낸 비율을 알림
class HttpFieldFeedbackServer implements FieldFeedbackServer {
  HttpFieldFeedbackServer({required String baseUrl, required String token})
    : _baseUri = Uri.parse(
        baseUrl.endsWith('/')
            ? baseUrl.substring(0, baseUrl.length - 1)
            : baseUrl,
      ),
      _token = token;

  // 시간 제한: 연결, 작은 요청(세션·사건), 묶음 업로드 (300MB 영상 기준 여유)
  static const Duration connectionTimeout = Duration(seconds: 10);
  static const Duration smallRequestTimeout = Duration(seconds: 20);
  static const Duration bundleTimeout = Duration(minutes: 20);
  // 영상 파트를 나눠 보내는 크기 (진행률 갱신 단위, 256KB)
  static const int videoChunkBytes = 256 * 1024;
  // 거절 사유로 남기는 서버 오류 글자 최대 길이
  static const int maximumServerReasonLength = 120;

  final Uri _baseUri;
  final String _token;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = connectionTimeout;

  @override
  Future<String> createSession(Map<String, Object?> sessionStart) async {
    final Map<String, Object?> response = await _sendJson(
      '/v1/sessions',
      FieldFeedbackEndpoint.createSession,
      utf8.encode(jsonEncode(sessionStart)),
      contentType: ContentType.json,
    );
    final Object? sessionId = response['session_id'];
    if (sessionId is! String || sessionId.isEmpty) {
      throw const FormatException('session_id missing');
    }
    return sessionId;
  }

  @override
  Future<void> postEvents(
    String sessionId,
    List<Map<String, Object?>> events,
  ) async {
    if (events.isEmpty) return;
    final String ndjson = events.map(jsonEncode).join('\n');
    await _sendJson(
      '/v1/sessions/$sessionId/events',
      FieldFeedbackEndpoint.postEvents,
      utf8.encode('$ndjson\n'),
      contentType: ContentType('application', 'x-ndjson', charset: 'utf-8'),
    );
  }

  @override
  Future<FieldFeedbackBundleReceipt> uploadBundle(
    String sessionId,
    FieldFeedbackBundle bundle, {
    required void Function(double sentFraction) onProgress,
  }) async {
    final String? videoPath = bundle.videoPath;
    final File? videoFile = videoPath == null ? null : File(videoPath);
    final int videoBytes = videoFile == null ? 0 : await videoFile.length();
    final String boundary =
        'ballpen-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(1 << 30)}';
    // 파트 3개: video(파일, 없으면 생략), debug(JSON), note(JSON)
    final List<int> videoHeader = videoFile == null
        ? const <int>[]
        : _partHeader(
            boundary,
            'video',
            fileName: videoFile.uri.pathSegments.last,
            contentType: 'video/mp4',
          );
    final List<int> jsonParts = <int>[
      if (videoFile != null) ...utf8.encode('\r\n'),
      ..._partHeader(boundary, 'debug', fileName: 'debug.json'),
      ...bundle.debugJsonBytes,
      ...utf8.encode('\r\n'),
      ..._partHeader(boundary, 'note', fileName: 'note.json'),
      ...bundle.noteJsonBytes,
      ...utf8.encode('\r\n--$boundary--\r\n'),
    ];
    final int totalBytes = videoHeader.length + videoBytes + jsonParts.length;
    final HttpClientRequest request = await _client.postUrl(
      _resolve('/v1/sessions/$sessionId/bundle'),
    );
    _authorize(request);
    request.headers.contentType = ContentType(
      'multipart',
      'form-data',
      parameters: <String, String>{'boundary': boundary},
    );
    request.contentLength = totalBytes;
    int sentBytes = 0;
    void addCounted(List<int> bytes) {
      request.add(bytes);
      sentBytes += bytes.length;
      onProgress(sentBytes / totalBytes);
    }

    if (videoFile != null) {
      addCounted(videoHeader);
      await for (final List<int> chunk in videoFile.openRead().transform(
        _ChunkResizer(videoChunkBytes),
      )) {
        addCounted(chunk);
        await request.flush();
      }
    }
    addCounted(jsonParts);
    final Map<String, Object?> response = await _readJson(
      await request.close().timeout(bundleTimeout),
      FieldFeedbackEndpoint.uploadBundle,
    );
    final Object? issueUrl = response['issue_url'];
    final Object? issueStatus = response['issue_status'];
    return (
      issueUrl: issueUrl is String ? issueUrl : null,
      issueStatus: issueStatus is String ? issueStatus : null,
    );
  }

  /// 작은 요청 1건: 본문 보내고 JSON 응답 읽기 (2xx 아니면 거절 예외)
  Future<Map<String, Object?>> _sendJson(
    String path,
    FieldFeedbackEndpoint endpoint,
    List<int> body, {
    required ContentType contentType,
  }) async {
    final HttpClientRequest request = await _client
        .postUrl(_resolve(path))
        .timeout(smallRequestTimeout);
    _authorize(request);
    request.headers.contentType = contentType;
    request.contentLength = body.length;
    request.add(body);
    final HttpClientResponse response = await request.close().timeout(
      smallRequestTimeout,
    );
    return _readJson(response, endpoint).timeout(smallRequestTimeout);
  }

  /// 응답 읽기: 2xx 면 JSON, 아니면 서버 오류 응답(error·detail)을 담은 거절 예외
  Future<Map<String, Object?>> _readJson(
    HttpClientResponse response,
    FieldFeedbackEndpoint endpoint,
  ) async {
    final String body = await utf8.decodeStream(response);
    final Map<String, Object?> decoded = _decodeObjectOrEmpty(body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FieldFeedbackRejectedException(
        response.statusCode,
        endpoint,
        errorCode: _shortTextOf(decoded['error']),
        detail: _shortTextOf(decoded['detail']),
      );
    }
    return decoded;
  }

  // 본문 > JSON 객체 (비었거나 객체가 아니거나 깨졌으면 빈 값: 프록시 오류 페이지 등)
  static Map<String, Object?> _decodeObjectOrEmpty(String body) {
    if (body.trim().isEmpty) return const <String, Object?>{};
    try {
      final Object? decoded = jsonDecode(body);
      return decoded is Map<String, Object?>
          ? decoded
          : const <String, Object?>{};
    } on FormatException {
      return const <String, Object?>{};
    }
  }

  // 서버 오류 글자 (문자열만, 최대 길이까지)
  static String? _shortTextOf(Object? serverText) {
    if (serverText is! String) return null;
    return serverText.length <= maximumServerReasonLength
        ? serverText
        : serverText.substring(0, maximumServerReasonLength);
  }

  void _authorize(HttpClientRequest request) =>
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');

  Uri _resolve(String path) => _baseUri.replace(path: '${_baseUri.path}$path');

  /// multipart 파트 머리 (경계 줄 + 이름·파일 이름 + 형식 + 빈 줄)
  static List<int> _partHeader(
    String boundary,
    String fieldName, {
    required String fileName,
    String contentType = 'application/json',
  }) => utf8.encode(
    '--$boundary\r\n'
    'Content-Disposition: form-data; name="$fieldName"; filename="${_quoteSafe(fileName)}"\r\n'
    'Content-Type: $contentType\r\n\r\n',
  );

  // 파일 이름의 따옴표·줄바꿈은 머리를 깨므로 밑줄로
  static String _quoteSafe(String fileName) =>
      fileName.replaceAll(RegExp(r'["\r\n]'), '_');
}

/// 파일 읽기 조각을 일정 크기로 다시 나눔 (진행률을 고르게)
class _ChunkResizer extends StreamTransformerBase<List<int>, List<int>> {
  const _ChunkResizer(this.chunkBytes);

  final int chunkBytes;

  @override
  Stream<List<int>> bind(Stream<List<int>> stream) async* {
    final BytesBuilder pending = BytesBuilder(copy: false);
    await for (final List<int> piece in stream) {
      pending.add(piece);
      if (pending.length >= chunkBytes) yield pending.takeBytes();
    }
    if (pending.isNotEmpty) yield pending.takeBytes();
  }
}
