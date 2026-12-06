import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

/// 현장 피드백 서버 계약 (시험 전용): 서버 시험과 같은 원본 파일을 읽어 가짜 서버가 같은 거절을 냄
/// 원본: server/field_feedback/contract/field_feedback_contract.json (서버 쪽 tests/test_contract.py 가 서버 코드와 같은지 단언)
/// 거절 4종: 400 invalid_field(객체 필드·mode·kind), 400 invalid_bundle(영상 없는 의견 보내기 묶음), 413 payload_too_large(요청 바이트), 413 too_many_lines(사건 줄 수)
/// 묶음 재전송 저장 규칙: 같은 세션에 다시 보내면 서버가 이전 debug.json·note.json 을 versions/ 에 보존 (응답 bundle_version)
class FieldFeedbackServerContract {
  FieldFeedbackServerContract._(Map<String, Object?> contractJson)
    : _sessionContract = contractJson['createSession']! as Map<String, Object?>,
      _eventsContract = contractJson['postEvents']! as Map<String, Object?>,
      _bundleContract = contractJson['uploadBundle']! as Map<String, Object?>;

  // flutter test 는 패키지 루트에서 실행 > 레포 기준 경로
  static const String contractFilePath =
      'server/field_feedback/contract/field_feedback_contract.json';

  /// 원본 파일 1회 읽기 (시험 전체 공유)
  static final FieldFeedbackServerContract shared =
      FieldFeedbackServerContract._(
        jsonDecode(File(contractFilePath).readAsStringSync())
            as Map<String, Object?>,
      );

  final Map<String, Object?> _sessionContract;
  final Map<String, Object?> _eventsContract;
  final Map<String, Object?> _bundleContract;

  Map<String, Object?> get _resendContract =>
      _bundleContract['resend']! as Map<String, Object?>;

  List<String> get acceptedModes =>
      (_sessionContract['acceptedModes']! as List<Object?>).cast<String>();

  List<String> get acceptedKinds =>
      (_sessionContract['acceptedKinds']! as List<Object?>).cast<String>();

  String get defaultKind => _sessionContract['defaultKind']! as String;

  /// 영상 없이 묶음을 받는 세션 종류 (자동 전송)
  List<String> get videoOptionalKinds =>
      (_bundleContract['videoOptionalKinds']! as List<Object?>).cast<String>();

  List<String> get sessionObjectFields =>
      (_sessionContract['objectFields']! as List<Object?>).cast<String>();

  int get maximumSessionRequestBytes =>
      _sessionContract['maximumRequestBytes']! as int;

  int get maximumEventsRequestBytes =>
      _eventsContract['maximumRequestBytes']! as int;

  int get maximumEventLinesPerRequest =>
      _eventsContract['maximumLinesPerRequest']! as int;

  int get maximumDebugBytes => _bundleContract['maximumDebugBytes']! as int;

  int get maximumNoteBytes => _bundleContract['maximumNoteBytes']! as int;

  /// 묶음 업로드 응답 JSON 키 전부
  List<String> get bundleResponseKeys =>
      (_bundleContract['responseKeys']! as List<Object?>).cast<String>();

  /// 재전송마다 보존하는 파일 이름 (앱이 보내는 JSON 파트 파일 이름과 같아야 함)
  List<String> get versionedFileNames =>
      (_resendContract['versionedFileNames']! as List<Object?>).cast<String>();

  /// 세션 생성 본문 검사 > 서버가 낼 거절 (통과면 null), 순서는 서버와 같음: 크기 > 객체 필드 > mode > kind
  FieldFeedbackRejectedException? rejectionForSessionStart(
    Map<String, Object?> sessionStart,
  ) {
    const FieldFeedbackEndpoint endpoint = FieldFeedbackEndpoint.createSession;
    final int requestBytes = utf8.encode(jsonEncode(sessionStart)).length;
    if (requestBytes > maximumSessionRequestBytes) {
      return _payloadTooLarge(endpoint, maximumSessionRequestBytes);
    }
    // 객체 필드: 빠지면 통과, 있으면 null 포함 객체가 아니면 거절 (서버 payload.get(key, {}) 와 같음)
    for (final String objectField in sessionObjectFields) {
      if (sessionStart.containsKey(objectField) &&
          sessionStart[objectField] is! Map) {
        return _invalidField(endpoint, '$objectField must be object');
      }
    }
    if (!acceptedModes.contains(sessionStart['mode'])) {
      return _invalidField(
        endpoint,
        'mode must be one of ${acceptedModes.join(',')}',
      );
    }
    if (!acceptedKinds.contains(sessionStart['kind'] ?? defaultKind)) {
      return _invalidField(
        endpoint,
        'kind must be one of ${acceptedKinds.join(',')}',
      );
    }
    return null;
  }

  /// 영상 없는 묶음 검사 > 거절 (통과면 null): 자동 전송 종류만 영상 생략 가능
  FieldFeedbackRejectedException? rejectionForMissingVideo(
    String? sessionKind,
  ) => videoOptionalKinds.contains(sessionKind ?? defaultKind)
      ? null
      : const FieldFeedbackRejectedException(
          400,
          FieldFeedbackEndpoint.uploadBundle,
          errorCode: 'invalid_bundle',
          detail: 'missing parts : video.mp4',
        );

  /// 사건 묶음 검사 (앱 본문과 같은 ndjson) > 거절 (통과면 null): 크기 > 줄 수
  FieldFeedbackRejectedException? rejectionForEvents(
    List<Map<String, Object?>> events,
  ) {
    const FieldFeedbackEndpoint endpoint = FieldFeedbackEndpoint.postEvents;
    final String ndjson = '${events.map(jsonEncode).join('\n')}\n';
    if (utf8.encode(ndjson).length > maximumEventsRequestBytes) {
      return _payloadTooLarge(endpoint, maximumEventsRequestBytes);
    }
    if (events.length > maximumEventLinesPerRequest) {
      return FieldFeedbackRejectedException(
        413,
        endpoint,
        errorCode: 'too_many_lines',
        detail: 'limit $maximumEventLinesPerRequest lines',
      );
    }
    return null;
  }

  /// 묶음 JSON 파트 검사 > 거절 (통과면 null): debug·note 크기 (영상 크기는 실제 파일이 없어 보지 않음)
  FieldFeedbackRejectedException? rejectionForBundleParts({
    required int debugBytes,
    required int noteBytes,
  }) {
    if (debugBytes <= maximumDebugBytes && noteBytes <= maximumNoteBytes) {
      return null;
    }
    return const FieldFeedbackRejectedException(
      413,
      FieldFeedbackEndpoint.uploadBundle,
      errorCode: 'payload_too_large',
    );
  }

  static FieldFeedbackRejectedException _invalidField(
    FieldFeedbackEndpoint endpoint,
    String detail,
  ) => FieldFeedbackRejectedException(
    400,
    endpoint,
    errorCode: 'invalid_field',
    detail: detail,
  );

  static FieldFeedbackRejectedException _payloadTooLarge(
    FieldFeedbackEndpoint endpoint,
    int limitBytes,
  ) => FieldFeedbackRejectedException(
    413,
    endpoint,
    errorCode: 'payload_too_large',
    detail: 'limit $limitBytes bytes',
  );
}
