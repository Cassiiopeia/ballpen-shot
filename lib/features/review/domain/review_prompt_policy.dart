/// 별점 요청 기록: 저장 성공 횟수, 마지막 요청 때의 횟수, 요청한 시각들
class ReviewPromptLedger {
  const ReviewPromptLedger({
    this.savedCount = 0,
    this.savedCountAtLastRequest = 0,
    this.requestedAt = const <DateTime>[],
  });

  factory ReviewPromptLedger.fromJson(Map<String, Object?> json) =>
      ReviewPromptLedger(
        savedCount: json['savedCount'] as int? ?? 0,
        savedCountAtLastRequest: json['savedCountAtLastRequest'] as int? ?? 0,
        requestedAt: <DateTime>[
          for (final Object? time
              in json['requestedAt'] as List<Object?>? ?? const <Object?>[])
            DateTime.parse(time! as String),
        ],
      );

  final int savedCount;
  final int savedCountAtLastRequest;
  // 오래된 것부터
  final List<DateTime> requestedAt;

  ReviewPromptLedger withSave() => ReviewPromptLedger(
    savedCount: savedCount + 1,
    savedCountAtLastRequest: savedCountAtLastRequest,
    requestedAt: requestedAt,
  );

  /// 요청 기록 추가 (한도 창 밖의 옛 시각은 버림)
  ReviewPromptLedger withRequest(DateTime now) => ReviewPromptLedger(
    savedCount: savedCount,
    savedCountAtLastRequest: savedCount,
    requestedAt: <DateTime>[
      ...requestedAt.where(
        (DateTime time) =>
            now.difference(time) < ReviewPromptPolicy.requestLimitWindow,
      ),
      now,
    ],
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'savedCount': savedCount,
    'savedCountAtLastRequest': savedCountAtLastRequest,
    'requestedAt': <String>[
      for (final DateTime time in requestedAt) time.toIso8601String(),
    ],
  };
}

/// 판정: 요청 또는 건너뛰는 사유
enum ReviewPromptDecision {
  request,
  tooFewSaves,
  requestedRecently,
  tooFewSavesSinceLastRequest,
  yearlyLimitReached,
}

/// 저장 뒤 별점 창을 요청할지
/// 처음은 2번째 저장, 그 뒤는 60일 지남 + 저장 5번 더, 최근 1년 3번까지
abstract final class ReviewPromptPolicy {
  static const int firstRequestSaveCount = 2;
  static const Duration minimumBetweenRequests = Duration(days: 60);
  static const int minimumSavesBetweenRequests = 5;
  static const int maximumRequestsPerWindow = 3;
  static const Duration requestLimitWindow = Duration(days: 365);

  static ReviewPromptDecision decide(ReviewPromptLedger ledger, DateTime now) {
    if (ledger.savedCount < firstRequestSaveCount) {
      return ReviewPromptDecision.tooFewSaves;
    }
    if (ledger.requestedAt.isEmpty) return ReviewPromptDecision.request;
    if (now.difference(ledger.requestedAt.last) < minimumBetweenRequests) {
      return ReviewPromptDecision.requestedRecently;
    }
    if (ledger.savedCount - ledger.savedCountAtLastRequest <
        minimumSavesBetweenRequests) {
      return ReviewPromptDecision.tooFewSavesSinceLastRequest;
    }
    final int recentCount = ledger.requestedAt
        .where((DateTime time) => now.difference(time) < requestLimitWindow)
        .length;
    return recentCount >= maximumRequestsPerWindow
        ? ReviewPromptDecision.yearlyLimitReached
        : ReviewPromptDecision.request;
  }
}
