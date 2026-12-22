import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 상황 흉내 값: 처음 실행, 보관함 많음, 저장 실패, 분석 실패, 분석 지연, 분석 결과 강제, 애니메이션 끄기, 광고 못 받음
/// 메모리에만 있어 앱을 다시 켜면 모두 해제
@immutable
class DevSimulation {
  const DevSimulation({
    this.isFirstRunSimulated = false,
    this.isLargeLibrarySimulated = false,
    this.isSaveFailureSimulated = false,
    this.isAnalysisFailureSimulated = false,
    this.isSlowAnalysisSimulated = false,
    this.forcedFlightCount = 0,
    this.forcedImpactSeconds = defaultForcedImpactSeconds,
    this.isAnimationDisabled = false,
    this.isAdUnavailableSimulated = false,
  });

  // 느린 기기 흉내: 분석 시작 전 기다리는 시간
  static const Duration slowAnalysisDelay = Duration(seconds: 8);

  // 강제 결과: 첫 타구 시각(초)과 타구 사이 간격(초)
  static const int defaultForcedImpactSeconds = 2;
  static const int forcedImpactIntervalSeconds = 4;

  final bool isFirstRunSimulated;
  final bool isLargeLibrarySimulated;
  final bool isSaveFailureSimulated;
  final bool isAnalysisFailureSimulated;
  final bool isSlowAnalysisSimulated;

  // 0이면 강제 안 함, 1 이상이면 분석 결과를 확정 타구 N개로 대체
  final int forcedFlightCount;
  final int forcedImpactSeconds;
  final bool isAnimationDisabled;
  final bool isAdUnavailableSimulated;

  /// 버튼 점 표시 대상: 앱 동작을 바꾸는 흉내가 하나라도 켜져 있음
  bool get hasActiveSimulation =>
      isFirstRunSimulated ||
      isLargeLibrarySimulated ||
      isSaveFailureSimulated ||
      isAnalysisFailureSimulated ||
      isSlowAnalysisSimulated ||
      forcedFlightCount > 0 ||
      isAnimationDisabled ||
      isAdUnavailableSimulated;

  /// 켜진 흉내 이름 목록 (상태 JSON용)
  List<String> get activeNames => <String>[
    if (isFirstRunSimulated) 'firstRun',
    if (isLargeLibrarySimulated) 'largeLibrary',
    if (isSaveFailureSimulated) 'saveFailure',
    if (isAnalysisFailureSimulated) 'analysisFailure',
    if (isSlowAnalysisSimulated) 'slowAnalysis',
    if (forcedFlightCount > 0) 'forcedFlights:$forcedFlightCount',
    if (isAnimationDisabled) 'animationDisabled',
    if (isAdUnavailableSimulated) 'adUnavailable',
  ];

  DevSimulation copyWith({
    bool? isFirstRunSimulated,
    bool? isLargeLibrarySimulated,
    bool? isSaveFailureSimulated,
    bool? isAnalysisFailureSimulated,
    bool? isSlowAnalysisSimulated,
    int? forcedFlightCount,
    int? forcedImpactSeconds,
    bool? isAnimationDisabled,
    bool? isAdUnavailableSimulated,
  }) => DevSimulation(
    isFirstRunSimulated: isFirstRunSimulated ?? this.isFirstRunSimulated,
    isLargeLibrarySimulated:
        isLargeLibrarySimulated ?? this.isLargeLibrarySimulated,
    isSaveFailureSimulated:
        isSaveFailureSimulated ?? this.isSaveFailureSimulated,
    isAnalysisFailureSimulated:
        isAnalysisFailureSimulated ?? this.isAnalysisFailureSimulated,
    isSlowAnalysisSimulated:
        isSlowAnalysisSimulated ?? this.isSlowAnalysisSimulated,
    forcedFlightCount: forcedFlightCount ?? this.forcedFlightCount,
    forcedImpactSeconds: forcedImpactSeconds ?? this.forcedImpactSeconds,
    isAnimationDisabled: isAnimationDisabled ?? this.isAnimationDisabled,
    isAdUnavailableSimulated:
        isAdUnavailableSimulated ?? this.isAdUnavailableSimulated,
  );
}

final devSimulationProvider =
    NotifierProvider<DevSimulationNotifier, DevSimulation>(
      DevSimulationNotifier.new,
    );

/// 흉내 값 변경: 상태 반영 + 로그, 애니메이션 끄기는 전역 시간 배율에 반영
class DevSimulationNotifier extends Notifier<DevSimulation> {
  // 애니메이션 끄기: 시간 배율을 거의 0으로 (0은 허용되지 않음)
  static const double animationDisabledTimeDilation = 0.001;

  @override
  DevSimulation build() => const DevSimulation();

  void update(DevSimulation Function(DevSimulation current) change) {
    final DevSimulation previous = state;
    state = change(previous);
    if (previous.isAnimationDisabled != state.isAnimationDisabled) {
      timeDilation = state.isAnimationDisabled
          ? animationDisabledTimeDilation
          : 1;
    }
    AppLogger.info(
      'dev simulation',
      'changed : ${state.activeNames.isEmpty ? 'none' : state.activeNames.join(',')}',
    );
  }
}
