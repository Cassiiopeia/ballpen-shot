import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/data/platform_memory_budget_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/device_memory_budget.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier_table.dart';

/// 분석 1건의 메모리 예산 기록 (현장 피드백 debug.json): 선택 등급, 시작 예산, 경고 횟수, 등급 변경 이력
class MemoryBudgetAnalysisRecord {
  MemoryBudgetAnalysisRecord({
    required this.selectedTier,
    required this.startBudget,
  });

  final MemoryBudgetTier selectedTier;
  final DeviceMemoryBudget? startBudget;
  final Stopwatch _clock = Stopwatch()..start();
  int memoryWarningCount = 0;
  // 각 행: 분석 시작 뒤 ms, 이전·새 등급, 사유(analysisStart·recentWarning·periodicRefresh·memoryWarning:<source>), 그때 예산 MB
  final List<Map<String, Object?>> tierChanges = <Map<String, Object?>>[];

  void addTierChange({
    required MemoryBudgetTier? from,
    required MemoryBudgetTier to,
    required String reason,
    required int? budgetMegabytes,
  }) => tierChanges.add(<String, Object?>{
    'atMs': _clock.elapsedMilliseconds,
    'from': from?.name,
    'to': to.name,
    'reason': reason,
    'budgetMb': budgetMegabytes,
  });

  Map<String, Object?> toJson(MemoryBudgetTier currentTier) =>
      <String, Object?>{
        'selectedTier': selectedTier.name,
        'currentTier': currentTier.name,
        'budgetMb': startBudget?.budgetMegabytes,
        'device': startBudget?.toJson(),
        'memoryWarningCount': memoryWarningCount,
        'tierChanges': tierChanges,
        'settings': MemoryBudgetTierTable.settingsOf(currentTier).toJson(),
      };
}

/// 기기별 동적 메모리 예산 (#223): 분석 시작 시 예산 > 등급 선택, 분석 중 주기 재확인(내리기만), 메모리 경고 시 즉시 한 단계 낮춤
/// 등급은 속도·메모리 값만 바꾸고 판정 결과는 바꾸지 않음 (MemoryBudgetTierTable)
class MemoryBudgetController {
  MemoryBudgetController({
    required MemoryBudgetReader reader,
    Duration refreshInterval = defaultRefreshInterval,
    DateTime Function() readNow = DateTime.now,
  }) : _reader = reader,
       _refreshInterval = refreshInterval,
       _readNow = readNow;

  /// 앱 전체 하나 (플랫폼 채널)
  static final MemoryBudgetController shared = MemoryBudgetController(
    reader: PlatformMemoryBudgetReader(),
  );

  // 분석 중 예산 다시 읽는 간격
  static const Duration defaultRefreshInterval = Duration(seconds: 2);
  // 등급을 올리기 전 조건이 이어져야 하는 시간, 바닥에서 이어 가기 전 여유가 이어져야 하는 시간
  static const Duration tierRaiseStableDuration = Duration(seconds: 10);
  static const Duration resumeStableDuration = Duration(seconds: 5);
  // 바닥에서 경고를 받은 뒤 이 시간 안에는 이어 가지 않음
  static const Duration hardWarningQuietDuration = Duration(seconds: 10);
  // 멈춤 최대 시간: 넘었을 때 여유가 있으면 이어 감, 없으면 메모리 부족 실패
  static const Duration maximumPauseDuration = Duration(minutes: 10);
  // 멈춘 동안 여유·앱 사용량을 남기는 간격 (재개 기준을 정할 근거, #471)
  static const Duration pauseSampleInterval = Duration(seconds: 10);
  // 분석 시작 직전 이 시간 안에 경고가 있었으면 선택 등급에서 한 단계 낮춤
  static const Duration recentWarningWindow = Duration(seconds: 60);
  static const String _logTag = 'memory budget';

  final MemoryBudgetReader _reader;
  final Duration _refreshInterval;
  final DateTime Function() _readNow;
  MemoryBudgetTier _currentTier = MemoryBudgetTierTable.unknownBudgetTier;
  int _activeAnalysisCount = 0;
  Timer? _refreshTimer;
  // 멈춤 한도까지 메모리가 안 돌아와 분석을 끝내기로 함 (분석이 끝날 때까지 읽기를 거절)
  bool _isStoppedForMemory = false;
  DateTime? _lastWarningAt;
  MemoryBudgetAnalysisRecord? _analysisRecord;
  bool _isListeningWarnings = false;
  // 직전 실행이 분석 중 꺼졌는지 (이 실행의 분석은 한 단계 낮춰 시작, #496)
  bool _hasInterruptedPreviousRun = false;
  // 바닥 멈춤 (#471): 멈춘 동안 true, 읽기는 waitWhilePausedForMemory 에서 기다림
  final ValueNotifier<bool> isPausedForMemory = ValueNotifier<bool>(false);
  // 분석 중 마지막으로 읽은 발열 상태가 느려질 수 있는 단계인지 (안내 문구용, 판단에는 안 씀)
  final ValueNotifier<bool> isDeviceHot = ValueNotifier<bool>(false);
  // 발열 단계 하한: Android MODERATE 2, iOS serious 2
  static const int hotThermalState = 2;
  Completer<void>? _resumeSignal;
  DateTime? _pausedAt;
  DateTime? _pauseSampledAt;
  // 마지막으로 읽은 앱 사용량 MB (기록용, 판단에는 안 씀)
  int? _footprintMegabytes;
  DateTime? _roomSince;
  DateTime? _raiseEligibleSince;
  DateTime? _hardWarningAt;

  /// 기록이 바뀔 때 (현장 피드백 기록기가 연결, 테스트 빌드 전용)
  void Function(Map<String, Object?> recordJson)? onRecordChanged;

  MemoryBudgetTier get currentTier => _currentTier;

  /// 지금 기기 상태 한 번 읽기 (분석 기록용, 등급 판단에는 안 씀)
  Future<DeviceMemoryBudget?> readDeviceStatus() => _reader.readMemoryBudget();

  MemoryBudgetTierSettings get currentSettings =>
      MemoryBudgetTierTable.settingsOf(_currentTier);

  /// 진행 중(또는 마지막) 분석 기록 (분석 전이면 null)
  Map<String, Object?>? get analysisRecordJson =>
      _analysisRecord?.toJson(_currentTier);

  /// 메모리 경고 받기 시작 (앱 시작 시 한 번)
  void startListeningMemoryWarnings() {
    if (_isListeningWarnings) return;
    _isListeningWarnings = true;
    _reader.listenMemoryWarnings(onMemoryWarning);
  }

  /// 직전 실행이 분석 도중 꺼짐 (앱 시작 때 한 번): 이 실행의 분석은 시작 등급을 한 단계 낮춤
  void noteInterruptedPreviousRun() => _hasInterruptedPreviousRun = true;

  /// 분석 시작: 첫 분석이면 예산 읽어 등급 선택(최근 경고 있으면 한 단계 낮춤, 메모리 부족 재시도면 low) + 주기 재확인 시작
  Future<void> beginAnalysis({bool isLowMemoryRetry = false}) async {
    _activeAnalysisCount++;
    if (_activeAnalysisCount > 1) return;
    _isStoppedForMemory = false;
    isDeviceHot.value = false;
    final DeviceMemoryBudget? budget = await _reader.readMemoryBudget();
    if (_activeAnalysisCount > 0) _noteThermalState(budget?.thermalState);
    final int? budgetMegabytes = budget?.budgetMegabytes;
    final MemoryBudgetTier selectedTier = MemoryBudgetTierTable.selectTier(
      budgetMegabytes,
    );
    final bool hasRecentWarning = _hasRecentWarning();
    final bool shouldStartLower =
        hasRecentWarning || _hasInterruptedPreviousRun;
    final MemoryBudgetTier startTier = isLowMemoryRetry
        ? MemoryBudgetTier.low
        : shouldStartLower
        ? selectedTier.lowerTier
        : selectedTier;
    final MemoryBudgetTier previousTier = _currentTier;
    _currentTier = startTier;
    _analysisRecord =
        MemoryBudgetAnalysisRecord(selectedTier: startTier, startBudget: budget)
          ..addTierChange(
            from: previousTier,
            to: startTier,
            reason: isLowMemoryRetry
                ? 'lowMemoryRetry'
                : hasRecentWarning
                ? 'recentWarning'
                : _hasInterruptedPreviousRun
                ? 'previousRunEnded'
                : 'analysisStart',
            budgetMegabytes: budgetMegabytes,
          );
    AppLogger.info(
      _logTag,
      'selected : tier=${startTier.name} budget=${budgetMegabytes ?? 'unknown'}MB'
      ' recentWarning=$hasRecentWarning',
    );
    _notifyRecordChanged();
    if (_activeAnalysisCount > 0) {
      _refreshTimer?.cancel();
      _refreshTimer = Timer.periodic(
        _refreshInterval,
        (_) => unawaited(refreshDuringAnalysis()),
      );
    }
  }

  /// 분석 끝 (성공·실패·취소 공통): 마지막 분석이면 주기 재확인 멈춤
  void endAnalysis() {
    if (_activeAnalysisCount == 0) return;
    _activeAnalysisCount--;
    if (_activeAnalysisCount > 0) return;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _raiseEligibleSince = null;
    // 다음 분석이 지난 분석의 발열 값을 읽지 않게
    isDeviceHot.value = false;
    _leaveMemoryPause('analysisEnded', null);
  }

  /// 발열 상태 > 안내용 값 (읽지 못하면 그대로)
  void _noteThermalState(int? thermalState) {
    if (thermalState == null) return;
    isDeviceHot.value = thermalState >= hotThermalState;
  }

  /// 분석 중 예산 재확인: 더 낮은 등급이 맞으면 바로 내림, 올리는 건 한 단계씩 조건이 이어질 때만, 바닥이면 멈춤·이어 가기
  Future<void> refreshDuringAnalysis() async {
    if (_activeAnalysisCount == 0) return;
    final DeviceMemoryBudget? budget = await _reader.readMemoryBudget();
    // 끝난 뒤 늦게 온 값은 버림
    if (_activeAnalysisCount > 0) _noteThermalState(budget?.thermalState);
    final int? budgetMegabytes = budget?.budgetMegabytes;
    if (budgetMegabytes == null || _activeAnalysisCount == 0) return;
    _footprintMegabytes = budget?.footprintMegabytes;
    _updateMemoryPause(budgetMegabytes);
    final MemoryBudgetTier refreshedTier = MemoryBudgetTierTable.selectTier(
      budgetMegabytes,
    );
    if (refreshedTier.index < _currentTier.index) {
      _raiseEligibleSince = null;
      _changeTier(refreshedTier, 'periodicRefresh', budgetMegabytes);
      return;
    }
    _raiseTierIfRoomStays(budgetMegabytes);
  }

  /// 한 단계 위 경계 + 여유를 넘는 상태가 일정 시간 이어지면 한 단계 올림 (멈춤 중·경고 직후는 올리지 않음)
  void _raiseTierIfRoomStays(int budgetMegabytes) {
    final MemoryBudgetTier candidateTier = _currentTier.higherTier;
    final DateTime now = _readNow();
    final bool hasRoom =
        candidateTier != _currentTier &&
        !isPausedForMemory.value &&
        !_hasRecentWarning() &&
        budgetMegabytes >=
            MemoryBudgetTierTable.minimumBudgetMegabytesOf(candidateTier) *
                MemoryBudgetTierTable.raiseTierMarginRatio;
    if (!hasRoom) {
      _raiseEligibleSince = null;
      return;
    }
    final DateTime eligibleSince = _raiseEligibleSince ??= now;
    if (now.difference(eligibleSince) < tierRaiseStableDuration) return;
    _raiseEligibleSince = null;
    _changeTier(candidateTier, 'periodicRefreshUp', budgetMegabytes);
  }

  /// 바닥(가장 낮은 등급)에서 예산 부족·경고면 멈춤, 예산이 돌아와 일정 시간 이어지면 이어 감, 너무 오래면 이어 감
  void _updateMemoryPause(int budgetMegabytes) {
    if (_isStoppedForMemory) return;
    final DateTime now = _readNow();
    if (!isPausedForMemory.value) {
      if (_currentTier == MemoryBudgetTier.low &&
          (budgetMegabytes < MemoryBudgetTierTable.pauseBelowBudgetMegabytes ||
              _hasHardWarning())) {
        _enterMemoryPause(budgetMegabytes);
      }
      return;
    }
    _samplePause(now, budgetMegabytes);
    final bool hasRoom =
        budgetMegabytes >= MemoryBudgetTierTable.resumeAtBudgetMegabytes &&
        !_hasHardWarning();
    if (!hasRoom) {
      _roomSince = null;
    } else if (now.difference(_roomSince ??= now) >= resumeStableDuration) {
      _leaveMemoryPause('memoryBack', budgetMegabytes);
      return;
    }
    final DateTime? pausedAt = _pausedAt;
    if (pausedAt == null || now.difference(pausedAt) < maximumPauseDuration) {
      return;
    }
    if (hasRoom) {
      _leaveMemoryPause('memoryBack', budgetMegabytes);
    } else {
      _stopForMemory(budgetMegabytes);
    }
  }

  /// 멈춘 동안 일정 간격으로 여유를 남김 (멈춤·이어 가기 판단은 바꾸지 않음)
  void _samplePause(DateTime now, int budgetMegabytes) {
    final DateTime? sampledAt = _pauseSampledAt;
    if (sampledAt != null && now.difference(sampledAt) < pauseSampleInterval) {
      return;
    }
    _pauseSampledAt = now;
    _recordPauseChange('pauseSample', budgetMegabytes);
  }

  /// 멈춘 채로 끝내기: 기다리던 읽기에 메모리 부족 예외 전달 (그대로 이어 가면 시스템이 앱을 종료)
  void _stopForMemory(int budgetMegabytes) {
    _isStoppedForMemory = true;
    final Completer<void>? resumeSignal = _resumeSignal;
    if (resumeSignal != null && !resumeSignal.isCompleted) {
      // 기다리는 읽기가 없을 때 처리되지 않은 오류가 되지 않게
      resumeSignal.future.ignore();
      resumeSignal.completeError(const AutoTrackOutOfMemoryException());
    }
    _recordPauseChange('stoppedForMemory', budgetMegabytes);
  }

  void _enterMemoryPause(int? budgetMegabytes) {
    if (isPausedForMemory.value) return;
    _pausedAt = _readNow();
    _pauseSampledAt = _pausedAt;
    _roomSince = null;
    _resumeSignal = Completer<void>();
    isPausedForMemory.value = true;
    _recordPauseChange('pausedForMemory', budgetMegabytes);
  }

  void _leaveMemoryPause(String reason, int? budgetMegabytes) {
    if (!isPausedForMemory.value) return;
    isPausedForMemory.value = false;
    _pausedAt = null;
    _roomSince = null;
    final Completer<void>? resumeSignal = _resumeSignal;
    _resumeSignal = null;
    if (resumeSignal != null && !resumeSignal.isCompleted) {
      resumeSignal.complete();
    }
    _recordPauseChange('resumed:$reason', budgetMegabytes);
  }

  void _recordPauseChange(String reason, int? budgetMegabytes) {
    if (_activeAnalysisCount > 0) {
      _analysisRecord?.addTierChange(
        from: _currentTier,
        to: _currentTier,
        reason: reason,
        budgetMegabytes: budgetMegabytes,
      );
    }
    AppLogger.info(
      _logTag,
      '$reason : tier=${_currentTier.name} budget=${budgetMegabytes ?? 'unknown'}MB'
      ' app=${_footprintMegabytes ?? 'unknown'}MB',
    );
    _notifyRecordChanged();
  }

  bool _hasHardWarning() {
    final DateTime? hardWarningAt = _hardWarningAt;
    return hardWarningAt != null &&
        _readNow().difference(hardWarningAt) <= hardWarningQuietDuration;
  }

  /// 멈춤 중이면 이어 갈 때까지 기다림 (읽기 시작 전 호출, 멈춤이 아니면 바로 끝)
  Future<void> waitWhilePausedForMemory() =>
      _resumeSignal?.future ?? Future<void>.value();

  /// 메모리 경고: 즉시 한 단계 낮춤 (분석 밖이면 다음 분석 시작 등급에 반영)
  void onMemoryWarning(String source) {
    _lastWarningAt = _readNow();
    final MemoryBudgetAnalysisRecord? record = _analysisRecord;
    if (_activeAnalysisCount > 0 && record != null) {
      record.memoryWarningCount++;
    }
    AppLogger.warning(
      _logTag,
      'memory warning : source=$source tier=${_currentTier.name}',
    );
    final MemoryBudgetTier lowered = _currentTier.lowerTier;
    if (lowered == _currentTier) {
      // 이미 가장 낮은 등급에서 받은 경고: 바닥, 분석 중이면 바로 멈춤
      _hardWarningAt = _readNow();
      if (_activeAnalysisCount > 0) _enterMemoryPause(null);
      _notifyRecordChanged();
      return;
    }
    _changeTier(lowered, 'memoryWarning:$source', null);
  }

  void _changeTier(MemoryBudgetTier tier, String reason, int? budgetMegabytes) {
    final MemoryBudgetTier previousTier = _currentTier;
    _currentTier = tier;
    if (_activeAnalysisCount > 0) {
      _analysisRecord?.addTierChange(
        from: previousTier,
        to: tier,
        reason: reason,
        budgetMegabytes: budgetMegabytes,
      );
    }
    AppLogger.info(
      _logTag,
      'tier changed : ${previousTier.name} -> ${tier.name} reason=$reason',
    );
    _notifyRecordChanged();
  }

  bool _hasRecentWarning() {
    final DateTime? lastWarningAt = _lastWarningAt;
    return lastWarningAt != null &&
        _readNow().difference(lastWarningAt) <= recentWarningWindow;
  }

  void _notifyRecordChanged() {
    final Map<String, Object?>? recordJson = analysisRecordJson;
    final void Function(Map<String, Object?>)? listener = onRecordChanged;
    if (recordJson == null || listener == null) return;
    try {
      listener(recordJson);
    } catch (_) {
      // 기록 실패는 분석에 영향 없음
    }
  }
}
