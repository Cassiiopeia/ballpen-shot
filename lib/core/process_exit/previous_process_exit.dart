import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';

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

/// 직전 프로세스 종료 정보: 분류, 시스템 원본 코드, 설명, 종료 시각, 크래시 스택
class PreviousProcessExit {
  const PreviousProcessExit({
    required this.reason,
    this.rawReasonCode,
    this.description,
    this.exitedAt,
    this.crashTrace,
  });

  /// 읽지 못함: 재시도 판정에서 제외 없음으로 취급
  static const PreviousProcessExit unknown = PreviousProcessExit(
    reason: PreviousProcessExitReason.unknown,
  );

  // 로그·묶음에 남기는 설명 최대 길이
  static const int maximumDescriptionLength = 100;
  // 크래시 스택 최대 길이 (16KB, android UncaughtCrashRecorder.MAXIMUM_TRACE_LENGTH 와 같음)
  static const int maximumCrashTraceLength = 16 * 1024;

  final PreviousProcessExitReason reason;
  final int? rawReasonCode;
  final String? description;
  final DateTime? exitedAt;

  /// Android 크래시 스택 (#281): JVM 미처리 예외(첫 줄 jvmUncaught), 네이티브 tombstone·ANR 기록 글자 (없으면 null)
  final String? crashTrace;

  /// 샷 처리와 무관한 종료(앱 업데이트·설치, 사용자 종료): 이때 끊긴 분석은 시도 횟수로 세지 않음
  bool get isUnrelatedToShotProcessing =>
      reason == PreviousProcessExitReason.packageUpdated ||
      reason == PreviousProcessExitReason.userRequested;

  /// 분석 중이던 샷 탓으로 볼 수 있는 종료: 크래시·ANR, 메모리 부족, 그 외
  /// 알 수 없음은 제외 (iOS 는 화면 밀어 끄기와 강제 종료를 구분하지 못함) (#526)
  bool get canBeShotFault =>
      !isUnrelatedToShotProcessing &&
      reason != PreviousProcessExitReason.unknown;

  /// 가속 장치 탓일 수 있는 종료: 크래시·ANR, 사유를 모르면 포함 (iOS, Android 11 미만) (#520)
  bool get canBeAcceleratorFault =>
      reason == PreviousProcessExitReason.crash ||
      reason == PreviousProcessExitReason.unknown;

  /// 채널 응답 > 종료 정보 (모양이 다르거나 모르는 이름이면 unknown, 크래시 스택은 그때도 유지)
  static PreviousProcessExit fromChannelMap(Object? channelValue) {
    if (channelValue is! Map) return unknown;
    final Object? crashTraceValue = channelValue['crashTrace'];
    final String? crashTrace = crashTraceValue is String
        ? LogValueSanitizer.sanitizeMultiline(
            crashTraceValue,
            maximumLength: maximumCrashTraceLength,
          )
        : null;
    final PreviousProcessExitReason? reason = PreviousProcessExitReason.values
        .where(
          (PreviousProcessExitReason value) =>
              value.name == channelValue['reason'],
        )
        .firstOrNull;
    if (reason == null) {
      return PreviousProcessExit(
        reason: PreviousProcessExitReason.unknown,
        crashTrace: crashTrace,
      );
    }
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
      crashTrace: crashTrace,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'exitReason': reason.name,
    'rawReasonCode': rawReasonCode,
    'description': description,
    'exitedAt': exitedAt?.toIso8601String(),
    // 스택 있을 때만 (없는 보고는 기존 4개 키 그대로)
    if (crashTrace != null) 'crashTrace': crashTrace,
  };
}
