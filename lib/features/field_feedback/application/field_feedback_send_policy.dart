import 'dart:math' as math;

import 'package:ballpen_shot/features/field_feedback/application/field_feedback_server.dart';

/// 보내기 실패 뒤 할 일 4개: 나중에 다시(연결·서버 문제), 세션 버림(생성 거절), 서버 세션 다시 만듦(서버에 세션 없음), 보낸 사건 묶음 버림(사건 거절)
enum FieldFeedbackFailureAction {
  retryLater,
  dropEntry,
  recreateServerSession,
  dropSentEvents,
}

/// 실패 > 할 일 판정: 다시 보내도 같은 결과인 거절(입력 오류 4xx)은 버려서 뒤 세션을 막지 않음
/// 인증(401·403)·시간 초과(408)·요청 수(429)·서버(5xx)·연결 오류는 나중에 다시
abstract final class FieldFeedbackSendPolicy {
  // 나중에 다시 보낼 상태 코드 (서버·토큰이 고쳐지면 성공)
  static const Set<int> _retryableStatusCodes = <int>{401, 403, 408, 429};
  // 서버에서 세션을 못 찾음 (보관 기간이 지나 지워짐 등)
  static const int _sessionNotFoundStatusCode = 404;

  static FieldFeedbackFailureAction actionFor(Object error) {
    if (error is! FieldFeedbackRejectedException) {
      return FieldFeedbackFailureAction.retryLater;
    }
    final int statusCode = error.statusCode;
    final bool isClientError = statusCode >= 400 && statusCode < 500;
    if (!isClientError || _retryableStatusCodes.contains(statusCode)) {
      return FieldFeedbackFailureAction.retryLater;
    }
    return switch (error.endpoint) {
      FieldFeedbackEndpoint.createSession =>
        FieldFeedbackFailureAction.dropEntry,
      FieldFeedbackEndpoint.postEvents
          when statusCode == _sessionNotFoundStatusCode =>
        FieldFeedbackFailureAction.recreateServerSession,
      FieldFeedbackEndpoint.postEvents =>
        FieldFeedbackFailureAction.dropSentEvents,
      FieldFeedbackEndpoint.uploadBundle =>
        FieldFeedbackFailureAction.retryLater,
    };
  }
}

/// 연속 실패 뒤 다시 보내기 간격: 10초 > 20초 > 40초 ... 최대 5분, 성공하면 처음부터
/// 진행 시계·실시간 사건의 자동 보내기만 따름 (피드백 보내기·앱 시작은 바로 시도)
class FieldFeedbackRetryBackoff {
  FieldFeedbackRetryBackoff({DateTime Function() readNow = DateTime.now})
    : _readNow = readNow;

  static const Duration initialDelay = Duration(seconds: 10);
  static const Duration maximumDelay = Duration(minutes: 5);

  final DateTime Function() _readNow;
  int _consecutiveFailureCount = 0;
  DateTime? _nextAttemptAt;

  int get consecutiveFailureCount => _consecutiveFailureCount;

  /// 자동 보내기를 해도 되는 때인지 (실패 뒤 기다림이 끝났는지)
  bool get isAttemptDue {
    final DateTime? nextAttemptAt = _nextAttemptAt;
    return nextAttemptAt == null || !_readNow().isBefore(nextAttemptAt);
  }

  void recordFailure() {
    _consecutiveFailureCount++;
    final int doublingCount = math.min(_consecutiveFailureCount - 1, 16);
    final int delayMilliseconds = math.min(
      initialDelay.inMilliseconds * (1 << doublingCount),
      maximumDelay.inMilliseconds,
    );
    _nextAttemptAt = _readNow().add(Duration(milliseconds: delayMilliseconds));
  }

  void recordSuccess() {
    _consecutiveFailureCount = 0;
    _nextAttemptAt = null;
  }
}
