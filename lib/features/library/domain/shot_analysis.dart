import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight_match.dart';

/// 샷 자동 분석 상태: pending 대기·분석 중, finished 끝남, failed 실패
enum ShotAnalysisStatus { pending, finished, failed }

/// 샷의 자동 분석 기록: 상태, 시도 횟수, 분석 도중 앱이 꺼진 횟수, 찾은 타구·후보 수, 끝난 시각, 분석 방식·걸린 시간, 실패 사유, 적용 대기 타구, 궤적 교체 요청
@immutable
class ShotAnalysis {
  const ShotAnalysis({
    required this.status,
    this.attemptCount = 0,
    this.interruptedAttemptCount = 0,
    this.confirmedShotCount = 0,
    this.possibleShotCount = 0,
    this.completedAt,
    this.methodKey,
    this.elapsedMilliseconds,
    this.failureReasonName,
    this.pendingFlights = const <BallFlight>[],
    this.shouldReplaceFlights = false,
    this.isUserRequested = false,
    this.hasUsedLowMemoryRetry = false,
    this.isStageSkippedForMemory = false,
    this.analysisRange,
  });

  /// 분석 요청 직후 (시도 0회)
  static const ShotAnalysis requested = ShotAnalysis(
    status: ShotAnalysisStatus.pending,
  );

  // 끝나지 않은 분석을 다시 시작하는 횟수 상한 (앱이 분석 도중 꺼진 경우)
  static const int maximumAttemptCount = 3;

  // 분석 도중 앱이 꺼진 횟수 상한: 닿으면 자동 시작하지 않고 멈춤, 칸을 눌러 이어 함 (크래시 루프 방지, #203, #526)
  static const int maximumInterruptedAttemptCount = 2;

  // JSON 키
  static const String _statusKey = 'status';
  static const String _attemptCountKey = 'attemptCount';
  static const String _interruptedAttemptCountKey = 'interruptedAttemptCount';
  static const String _confirmedShotCountKey = 'confirmedShotCount';
  static const String _possibleShotCountKey = 'possibleShotCount';
  static const String _completedAtKey = 'completedAt';
  static const String _methodKeyKey = 'methodKey';
  static const String _elapsedMillisecondsKey = 'elapsedMs';
  static const String _failureReasonKey = 'failureReason';
  static const String _pendingFlightsKey = 'pendingFlights';
  static const String _shouldReplaceFlightsKey = 'shouldReplaceFlights';
  static const String _isUserRequestedKey = 'isUserRequested';
  static const String _hasUsedLowMemoryRetryKey = 'hasUsedLowMemoryRetry';
  static const String _isStageSkippedForMemoryKey = 'isStageSkippedForMemory';
  static const String _analysisRangeKey = 'analysisRange';

  final ShotAnalysisStatus status;

  /// 분석을 시작한 횟수
  final int attemptCount;

  /// 분석이 진행 중일 때 앱이 꺼진 횟수 (다시 분석 요청 전까지 누적, 이전 저장분은 0)
  final int interruptedAttemptCount;
  final int confirmedShotCount;
  final int possibleShotCount;

  /// 끝나거나 실패한 시각 (pending이면 null)
  final DateTime? completedAt;

  /// 분석 방식 결과 키: AnalysisMethodSettings.resultKey (finished일 때만, 이전 저장분은 null)
  final String? methodKey;

  /// 분석에 걸린 시간 (finished일 때만, 이전 저장분은 null)
  final int? elapsedMilliseconds;

  /// 실패 사유 분류 이름: FailureReason.name (failed일 때만)
  final String? failureReasonName;

  /// 사용자가 저장한 궤적이 있어 바로 넣지 않은 자동 결과 (편집기에서 적용 여부를 물음)
  final List<BallFlight> pendingFlights;

  /// 끝나면 확인된 타구로 저장된 궤적을 교체 (보관함 다시 분석, pending일 때만 의미, 이전 저장분은 false)
  final bool shouldReplaceFlights;

  /// 사용자가 다시 분석을 요청한 결과인지: 같은 타구라도 선이 다르면 교체를 물음 (이전 저장분은 false)
  final bool isUserRequested;

  /// 거듭 꺼진 뒤 사용자가 이어 하기를 눌러 낮은 메모리 설정으로 도는지 (#281, #526, pending 동안만 의미, 이전 저장분은 false)
  final bool hasUsedLowMemoryRetry;

  /// 끝난 결과가 낮은 메모리 설정으로 단계를 뺀 것인지 (finished 일 때만, 표시 전용, #1097)
  final bool isStageSkippedForMemory;

  /// 분석할 영상 구간, 원본 영상 기준 (null 이면 전체, 이전 저장분 포함). 다시 분석해도 유지 (#738)
  final AnalysisRange? analysisRange;

  bool get canRetry => attemptCount < maximumAttemptCount;

  /// 분석 도중 앱이 상한만큼 꺼져 멈춘 상태 (실패 아님, 자동 시작하지 않음)
  bool get isPausedByInterruptions =>
      status == ShotAnalysisStatus.pending &&
      interruptedAttemptCount >= maximumInterruptedAttemptCount;

  /// 분석 시작: 시도 횟수 +1
  ShotAnalysis withAttemptStarted() => ShotAnalysis(
    status: ShotAnalysisStatus.pending,
    attemptCount: attemptCount + 1,
    interruptedAttemptCount: interruptedAttemptCount,
    pendingFlights: pendingFlights,
    shouldReplaceFlights: shouldReplaceFlights,
    isUserRequested: isUserRequested,
    hasUsedLowMemoryRetry: hasUsedLowMemoryRetry,
    analysisRange: analysisRange,
  );

  /// 샷 처리와 무관한 종료(앱 업데이트·설치, 사용자 종료)로 끊긴 시도를 되돌림: 시도 횟수 -1 (0 미만 없음)
  ShotAnalysis withAttemptReverted() =>
      _copyWithCounts(attemptCount: attemptCount > 0 ? attemptCount - 1 : 0);

  /// 분석 도중 앱이 꺼짐: 꺼진 횟수 +1
  ShotAnalysis withAttemptInterrupted() =>
      _copyWithCounts(interruptedAttemptCount: interruptedAttemptCount + 1);

  /// 멈춤에서 이어 하기: 낮은 메모리 설정, 시도 0회, 한 번 더 꺼지면 다시 멈춤
  ShotAnalysis withPausedResumed() => _copyWithCounts(
    attemptCount: 0,
    interruptedAttemptCount: maximumInterruptedAttemptCount - 1,
    hasUsedLowMemoryRetry: true,
  );

  /// 답한 타구(적용·닫기)만 적용 대기에서 뺌, 같은 타격 시각 기준
  ShotAnalysis withoutPendingFlights(List<BallFlight> answeredFlights) =>
      ShotAnalysis(
        pendingFlights: <BallFlight>[
          for (final BallFlight flight in pendingFlights)
            if (!answeredFlights.any(flight.isSameImpactAs)) flight,
        ],
        status: status,
        attemptCount: attemptCount,
        interruptedAttemptCount: interruptedAttemptCount,
        confirmedShotCount: confirmedShotCount,
        possibleShotCount: possibleShotCount,
        completedAt: completedAt,
        methodKey: methodKey,
        elapsedMilliseconds: elapsedMilliseconds,
        failureReasonName: failureReasonName,
        shouldReplaceFlights: shouldReplaceFlights,
        isUserRequested: isUserRequested,
        isStageSkippedForMemory: isStageSkippedForMemory,
        analysisRange: analysisRange,
      );

  /// 사용자 편집 저장 뒤: 궤적 교체 요청 취소 (방금 고친 선을 덮어쓰지 않게)
  /// 직접 요청한 분석의 적용 대기는 답할 때까지 유지, 그 밖은 비움
  ShotAnalysis withUserEditSaved() => ShotAnalysis(
    status: status,
    attemptCount: attemptCount,
    interruptedAttemptCount: interruptedAttemptCount,
    confirmedShotCount: confirmedShotCount,
    possibleShotCount: possibleShotCount,
    completedAt: completedAt,
    methodKey: methodKey,
    elapsedMilliseconds: elapsedMilliseconds,
    failureReasonName: failureReasonName,
    pendingFlights: isUserRequested ? pendingFlights : const <BallFlight>[],
    isUserRequested: isUserRequested,
    isStageSkippedForMemory: isStageSkippedForMemory,
    analysisRange: analysisRange,
  );

  /// 횟수만 바꾼 사본 (나머지 기록 유지)
  ShotAnalysis _copyWithCounts({
    int? attemptCount,
    int? interruptedAttemptCount,
    bool? hasUsedLowMemoryRetry,
  }) => ShotAnalysis(
    status: status,
    attemptCount: attemptCount ?? this.attemptCount,
    interruptedAttemptCount:
        interruptedAttemptCount ?? this.interruptedAttemptCount,
    confirmedShotCount: confirmedShotCount,
    possibleShotCount: possibleShotCount,
    completedAt: completedAt,
    methodKey: methodKey,
    elapsedMilliseconds: elapsedMilliseconds,
    failureReasonName: failureReasonName,
    pendingFlights: pendingFlights,
    shouldReplaceFlights: shouldReplaceFlights,
    isUserRequested: isUserRequested,
    hasUsedLowMemoryRetry: hasUsedLowMemoryRetry ?? this.hasUsedLowMemoryRetry,
    isStageSkippedForMemory: isStageSkippedForMemory,
    analysisRange: analysisRange,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    _statusKey: status.name,
    _attemptCountKey: attemptCount,
    if (interruptedAttemptCount > 0)
      _interruptedAttemptCountKey: interruptedAttemptCount,
    _confirmedShotCountKey: confirmedShotCount,
    _possibleShotCountKey: possibleShotCount,
    _completedAtKey: completedAt?.toIso8601String(),
    if (methodKey != null) _methodKeyKey: methodKey,
    if (elapsedMilliseconds != null)
      _elapsedMillisecondsKey: elapsedMilliseconds,
    _failureReasonKey: failureReasonName,
    _pendingFlightsKey: <Object?>[
      for (final BallFlight flight in pendingFlights) flight.toJson(),
    ],
    if (shouldReplaceFlights) _shouldReplaceFlightsKey: true,
    if (isUserRequested) _isUserRequestedKey: true,
    if (hasUsedLowMemoryRetry) _hasUsedLowMemoryRetryKey: true,
    if (isStageSkippedForMemory) _isStageSkippedForMemoryKey: true,
    if (analysisRange != null) _analysisRangeKey: analysisRange!.toJson(),
  };

  /// JSON > 분석 기록 (객체가 아니거나 상태를 읽을 수 없으면 null = 분석 기록 없음)
  static ShotAnalysis? fromJson(Object? json) {
    if (json is! Map) return null;
    final ShotAnalysisStatus? status = ShotAnalysisStatus.values
        .where((ShotAnalysisStatus status) => status.name == json[_statusKey])
        .firstOrNull;
    if (status == null) return null;
    final Object? completedAtValue = json[_completedAtKey];
    final Object? failureReasonValue = json[_failureReasonKey];
    final Object? methodKeyValue = json[_methodKeyKey];
    final Object? elapsedMillisecondsValue = json[_elapsedMillisecondsKey];
    final Object? pendingFlightValues = json[_pendingFlightsKey];
    return ShotAnalysis(
      status: status,
      attemptCount: _readCount(json[_attemptCountKey]),
      interruptedAttemptCount: _readCount(json[_interruptedAttemptCountKey]),
      confirmedShotCount: _readCount(json[_confirmedShotCountKey]),
      possibleShotCount: _readCount(json[_possibleShotCountKey]),
      completedAt: completedAtValue is String
          ? DateTime.tryParse(completedAtValue)
          : null,
      methodKey: methodKeyValue is String ? methodKeyValue : null,
      elapsedMilliseconds:
          elapsedMillisecondsValue is int && elapsedMillisecondsValue >= 0
          ? elapsedMillisecondsValue
          : null,
      failureReasonName: failureReasonValue is String
          ? failureReasonValue
          : null,
      pendingFlights: <BallFlight>[
        if (pendingFlightValues is List)
          for (final Object? flightValue in pendingFlightValues)
            if (BallFlight.fromJson(flightValue) case final BallFlight flight
                when flight.points.isNotEmpty)
              flight,
      ],
      shouldReplaceFlights: json[_shouldReplaceFlightsKey] == true,
      isUserRequested: json[_isUserRequestedKey] == true,
      hasUsedLowMemoryRetry: json[_hasUsedLowMemoryRetryKey] == true,
      isStageSkippedForMemory: json[_isStageSkippedForMemoryKey] == true,
      analysisRange: AnalysisRange.fromJson(json[_analysisRangeKey]),
    );
  }

  /// 0 이상 정수가 아니면 0
  static int _readCount(Object? countValue) =>
      countValue is int && countValue > 0 ? countValue : 0;
}
