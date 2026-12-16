import 'dart:async';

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
  static const Duration defaultRefreshInterval = Duration(seconds: 5);
  // 분석 시작 직전 이 시간 안에 경고가 있었으면 선택 등급에서 한 단계 낮춤
  static const Duration recentWarningWindow = Duration(seconds: 60);
  static const String _logTag = 'memory budget';

  final MemoryBudgetReader _reader;
  final Duration _refreshInterval;
  final DateTime Function() _readNow;
  MemoryBudgetTier _currentTier = MemoryBudgetTierTable.unknownBudgetTier;
  int _activeAnalysisCount = 0;
  Timer? _refreshTimer;
  DateTime? _lastWarningAt;
  MemoryBudgetAnalysisRecord? _analysisRecord;
  bool _isListeningWarnings = false;
  // 직전 실행이 분석 중 꺼졌는지 (이 실행의 분석은 한 단계 낮춰 시작, #496)
  bool _hasInterruptedPreviousRun = false;

  /// 기록이 바뀔 때 (현장 피드백 기록기가 연결, 테스트 빌드 전용)
  void Function(Map<String, Object?> recordJson)? onRecordChanged;

  MemoryBudgetTier get currentTier => _currentTier;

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
    final DeviceMemoryBudget? budget = await _reader.readMemoryBudget();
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
  }

  /// 분석 중 예산 재확인: 더 낮은 등급이 맞으면 내림 (올리지 않음: 경고 뒤 다시 늘어나는 것 방지)
  Future<void> refreshDuringAnalysis() async {
    if (_activeAnalysisCount == 0) return;
    final DeviceMemoryBudget? budget = await _reader.readMemoryBudget();
    final int? budgetMegabytes = budget?.budgetMegabytes;
    if (budgetMegabytes == null) return;
    final MemoryBudgetTier refreshedTier = MemoryBudgetTierTable.selectTier(
      budgetMegabytes,
    );
    if (refreshedTier.index >= _currentTier.index) return;
    _changeTier(refreshedTier, 'periodicRefresh', budgetMegabytes);
  }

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
