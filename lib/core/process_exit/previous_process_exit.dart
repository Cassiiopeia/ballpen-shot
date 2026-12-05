/// 직전 프로세스 종료 사유 분류: lowMemory 메모리 부족, crash 크래시·ANR, userRequested 사용자 종료,
/// packageUpdated 앱 업데이트·설치(iOS 는 앱 버전 바뀜), other 그 외, unknown 알 수 없음 (읽지 못함, Android 11 미만, iOS 그 외)
enum PreviousProcessExitReason {
  lowMemory,
  crash,
  userRequested,
  packageUpdated,
  other,
  unknown,
}

/// 직전 프로세스 종료 정보: 분류, 시스템 원본 코드, 설명, 종료 시각
class PreviousProcessExit {
  const PreviousProcessExit({
    required this.reason,
    this.rawReasonCode,
    this.description,
    this.exitedAt,
  });

  /// 읽지 못함: 재시도 판정에서 제외 없음으로 취급
  static const PreviousProcessExit unknown = PreviousProcessExit(
    reason: PreviousProcessExitReason.unknown,
  );

  // 로그·묶음에 남기는 설명 최대 길이
  static const int maximumDescriptionLength = 100;

  final PreviousProcessExitReason reason;
  final int? rawReasonCode;
  final String? description;
  final DateTime? exitedAt;

  /// 샷 처리와 무관한 종료(앱 업데이트·설치, 사용자 종료): 이때 끊긴 분석은 시도 횟수로 세지 않음
  bool get isUnrelatedToShotProcessing =>
      reason == PreviousProcessExitReason.packageUpdated ||
      reason == PreviousProcessExitReason.userRequested;

  /// 채널 응답 > 종료 정보 (모양이 다르거나 모르는 이름이면 unknown)
  static PreviousProcessExit fromChannelMap(Object? channelValue) {
    if (channelValue is! Map) return unknown;
    final PreviousProcessExitReason? reason = PreviousProcessExitReason.values
        .where(
          (PreviousProcessExitReason value) =>
              value.name == channelValue['reason'],
        )
        .firstOrNull;
    if (reason == null) return unknown;
    final Object? rawReasonCode = channelValue['rawReasonCode'];
    final Object? description = channelValue['description'];
    final Object? exitedAtMilliseconds = channelValue['exitedAtMs'];
    return PreviousProcessExit(
      reason: reason,
      rawReasonCode: rawReasonCode is int ? rawReasonCode : null,
      description: description is String
          ? description.length > maximumDescriptionLength
                ? description.substring(0, maximumDescriptionLength)
                : description
          : null,
      exitedAt: exitedAtMilliseconds is int
          ? DateTime.fromMillisecondsSinceEpoch(exitedAtMilliseconds)
          : null,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'exitReason': reason.name,
    'rawReasonCode': rawReasonCode,
    'description': description,
    'exitedAt': exitedAt?.toIso8601String(),
  };
}
