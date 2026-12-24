/// 직전 프로세스 비정상 종료 판정 (테스트 빌드 자동 전송): debug.json previousProcess 모양 > 사유 이름 또는 null(정상)
/// 비정상 3가지: 종료 사유(crash·lowMemory·interruptedWhileAnalyzing), iOS 분석 중 표식 남음, 최근 분석 요약에 끝(outcome)이 없음
/// 앱 업데이트·설치, 사용자 종료는 분석 중이었어도 정상으로 봄
abstract final class AbnormalExitJudge {
  // 종료 사유 이름: Android ApplicationExitInfo 분류 + iOS 추정 (previous_process_exit.dart, ios_previous_exit_estimator.dart)
  static const Set<String> abnormalExitReasons = <String>{
    'crash',
    'lowMemory',
    'interruptedWhileAnalyzing',
    // 옛 저장 값
    'lowMemoryLikely',
  };
  static const Set<String> intendedExitReasons = <String>{
    'packageUpdated',
    'userRequested',
  };
  // 분석 도중 끊김 사유 이름 (종료 사유가 위 셋이 아닐 때)
  static const String analysisInterruptedReason = 'analysisInterrupted';

  /// 비정상이면 사유 이름 (종료 사유 우선, 다음 분석 도중 끊김), 정상이면 null
  static String? findAbnormalReason(Map<String, Object?> previousProcess) {
    final Object? exitReason = previousProcess['exitReason'];
    if (abnormalExitReasons.contains(exitReason)) return exitReason! as String;
    if (intendedExitReasons.contains(exitReason)) return null;
    final bool hasAnalyzingMarker =
        previousProcess['hasAnalyzingMarker'] == true;
    return hasAnalyzingMarker || _hasUnfinishedLastAnalysis(previousProcess)
        ? analysisInterruptedReason
        : null;
  }

  /// 직전 프로세스 지문 (같은 직전 파일을 다음 실행에서 또 읽어도 같은 값): 종료·생명주기 시각, 최근 분석 id·저장 시각, 마지막 로그 줄
  static String fingerprintOf(Map<String, Object?> previousProcess) {
    final Object? lastAnalysis = previousProcess['lastAnalysis'];
    final Object? appLog = previousProcess['appLog'];
    return <Object?>[
      previousProcess['exitedAt'],
      previousProcess['lastLifecycleChangedAt'],
      if (lastAnalysis is Map) ...<Object?>[
        lastAnalysis['local_session_id'],
        lastAnalysis['savedAt'],
      ],
      if (appLog is List && appLog.isNotEmpty) appLog.last,
    ].whereType<Object>().join('|');
  }

  static bool _hasUnfinishedLastAnalysis(Map<String, Object?> previousProcess) {
    final Object? lastAnalysis = previousProcess['lastAnalysis'];
    return lastAnalysis is Map && lastAnalysis['outcome'] == null;
  }
}
