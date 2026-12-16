import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/data/inference_accelerator_run_marker.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';

/// 히트맵 실행 장치 상태 (#320, #488): 고른 장치, CPU 복귀, 가속 분석 표식
/// 복귀 3가지: 세션 생성·추론 실패, 비정상 출력(NaN·무한대), 직전 실행이 가속 분석 중 꺼짐 (표식)
/// 앱이 뒤에 있는 동안: GPU 장치는 CPU 로 추론, 표식 지움, 백그라운드 전환에 걸린 실패는 고장으로 보지 않음
class HeatmapAcceleratorSelection {
  // 현장 기록 메모 줄 머리글: "inference accelerator : XNNPACK" (가속 장치 실패는 "... failed > CPU : 원인")
  static const String acceleratorNotePrefix = 'inference accelerator : ';
  static const String _logTag = 'ball model runtime';

  // 고른 실행 장치 (기본 CPU, 첫 실행 측정·개발자 도구가 바꿈), 다음 히트맵 세션부터 적용
  InferenceAccelerator _selectedAccelerator = InferenceAccelerator.cpu;
  // 가속 장치가 실패해 CPU 로 돌아갔는지 (다시 고르기 전까지 CPU)
  bool _hasFallenBackToCpu = false;
  // 가속 분석 표식 (측정이 가속 장치를 골랐을 때만, 그 외 null)
  InferenceAcceleratorRunMarker? _runMarker;
  // 고른 장치 적용 (표식 읽기) 끝, 분석 시작 전에 기다림
  Future<void> _defaultApplied = Future<void>.value();
  // 이번 분석이 표식을 남겼는지
  bool _isRunMarked = false;
  bool _isAnalyzing = false;
  bool _isAppInForeground = true;
  // 앱이 앞 화면을 벗어난 횟수 (추론 도중에 벗어났는지 판정)
  int _backgroundDepartureCount = 0;
  // 표식 쓰기 순서 보장 (앞뒤 전환이 잇달아 와도 마지막 상태가 남음)
  Future<void> _pendingMarkerWrite = Future<void>.value();

  /// 히트맵 세션이 실제로 쓰는 실행 장치 (고른 장치, 실패 뒤에는 CPU)
  InferenceAccelerator get activeAccelerator =>
      _hasFallenBackToCpu ? InferenceAccelerator.cpu : _selectedAccelerator;

  /// 지금 추론에 쓸 장치 (앱이 뒤에 있고 백그라운드에서 못 돌리는 장치면 CPU)
  InferenceAccelerator get runnableAccelerator =>
      _isAppInForeground || activeAccelerator.canRunInBackground
      ? activeAccelerator
      : InferenceAccelerator.cpu;

  /// 추론 시작 시점 값 (tryExcuseBackgroundFailure 에 넘김)
  int get backgroundDepartureCount => _backgroundDepartureCount;

  /// 앱 앞뒤 전환: 분석 중이면 표식을 뒤에서는 지우고 돌아오면 다시 남김
  Future<void> handleForegroundChanged({required bool isForeground}) async {
    if (_isAppInForeground == isForeground) return;
    _isAppInForeground = isForeground;
    if (!isForeground) _backgroundDepartureCount++;
    if (_isAnalyzing) await _syncRunMarker();
  }

  /// 개발자 도구에서 고름: CPU 복귀·끊김 표식 지움
  Future<void> select(InferenceAccelerator accelerator) async {
    _selectedAccelerator = accelerator;
    _hasFallenBackToCpu = false;
    await _writeMarker(
      (InferenceAcceleratorRunMarker marker) => marker.clear(),
    );
  }

  /// 첫 실행 측정이 고른 장치 적용: 직전 실행이 가속 분석 중 꺼졌으면 CPU, 아니면 고른 장치
  void applyChosenAccelerator({
    required InferenceAccelerator recommended,
    required InferenceAcceleratorRunMarker marker,
  }) {
    _runMarker = marker;
    _defaultApplied = _applyDefault(recommended, marker);
  }

  Future<void> _applyDefault(
    InferenceAccelerator recommended,
    InferenceAcceleratorRunMarker marker,
  ) async {
    try {
      final String? interruptedLabel = await marker
          .readInterruptedAccelerator();
      if (interruptedLabel == null) {
        _selectedAccelerator = recommended;
        return;
      }
      _record(
        '$acceleratorNotePrefix$interruptedLabel interrupted last run > ${InferenceAccelerator.cpu.label}',
      );
    } on Object catch (error) {
      // 표식을 못 읽으면 끊겼는지 몰라 CPU 유지
      AppLogger.warning(
        _logTag,
        'accelerator marker read failed',
        error: error,
      );
    }
  }

  /// 분석 시작 (첫 분석만): 기본값 판정 기다림 > 앞 화면의 가속 장치면 표식
  Future<void> beginAnalysis() async {
    await _defaultApplied;
    _isAnalyzing = true;
    await _syncRunMarker();
  }

  /// 분석 끝 (마지막 분석, 성공·실패·취소 공통): 표식 지움, 가속 분석이었으면 끊긴 횟수 0
  Future<void> endAnalysis() async {
    _isAnalyzing = false;
    final bool hasMarkedRun = _isRunMarked;
    await _clearRunMarker();
    // 가속 분석이 앱 종료 없이 끝남 > 연달아 끊긴 횟수 0
    if (hasMarkedRun) {
      await _writeMarker(
        (InferenceAcceleratorRunMarker marker) => marker.resetInterruptions(),
      );
    }
  }

  /// 표식 맞추기: 앞 화면 + 가속 장치면 남김, 아니면 지움
  Future<void> _syncRunMarker() async {
    if (!_isAppInForeground || activeAccelerator == InferenceAccelerator.cpu) {
      return _clearRunMarker();
    }
    _isRunMarked = true;
    final String acceleratorLabel = activeAccelerator.label;
    await _writeMarker(
      (InferenceAcceleratorRunMarker marker) =>
          marker.markRunning(acceleratorLabel),
    );
  }

  Future<void> _clearRunMarker() async {
    if (!_isRunMarked) return;
    _isRunMarked = false;
    await _writeMarker(
      (InferenceAcceleratorRunMarker marker) => marker.clear(),
    );
  }

  /// 백그라운드 전환에 걸린 실패면 true (뒤에 있거나 추론 도중 벗어남): 현장 기록만 남기고 고른 장치 유지
  bool tryExcuseBackgroundFailure(
    InferenceAccelerator failedAccelerator,
    Object error, {
    required int departureCountAtStart,
  }) {
    final bool hasLeftForeground =
        !_isAppInForeground ||
        _backgroundDepartureCount != departureCountAtStart;
    if (failedAccelerator.canRunInBackground || !hasLeftForeground) {
      return false;
    }
    _record(
      '$acceleratorNotePrefix${failedAccelerator.label} interrupted by background > ${InferenceAccelerator.cpu.label} once : $error',
    );
    return true;
  }

  /// 가속 장치 실패 (첫 1회만 true): CPU 로 바꾸고 현장 기록 메모
  bool tryFallBackToCpu(InferenceAccelerator failedAccelerator, Object error) {
    if (_hasFallenBackToCpu) return false;
    _hasFallenBackToCpu = true;
    _record(
      '$acceleratorNotePrefix${failedAccelerator.label} failed > ${InferenceAccelerator.cpu.label} : $error',
    );
    return true;
  }

  /// 표식 쓰기 (표식 없음은 그대로, 실패는 분석에 영향 없음)
  Future<void> _writeMarker(
    Future<void> Function(InferenceAcceleratorRunMarker marker) write,
  ) async {
    final InferenceAcceleratorRunMarker? marker = _runMarker;
    if (marker == null) return;
    await (_pendingMarkerWrite = _pendingMarkerWrite.then((_) async {
      try {
        await write(marker);
      } on Object catch (error) {
        AppLogger.warning(
          _logTag,
          'accelerator marker write failed',
          error: error,
        );
      }
    }));
  }

  static void _record(String line) {
    AppLogger.warning(_logTag, line);
    AnalysisTrace.noted(line);
  }
}
