import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/data/inference_accelerator_run_marker.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';

/// 히트맵 실행 장치 상태 (#320): 고른 장치, CPU 복귀, 테스트 빌드 기본값, 가속 분석 표식
/// 복귀 3가지: 세션 생성·추론 실패, 비정상 출력(NaN·무한대), 직전 실행이 가속 분석 중 꺼짐 (표식)
class HeatmapAcceleratorSelection {
  // 현장 기록 메모 줄 머리글: "inference accelerator : XNNPACK" (가속 장치 실패는 "... failed > CPU : 원인")
  static const String acceleratorNotePrefix = 'inference accelerator : ';
  static const String _logTag = 'ball model runtime';

  // 고른 실행 장치 (정식 빌드 CPU, 테스트 빌드 기본값·개발자 도구), 다음 히트맵 세션부터 적용
  InferenceAccelerator _selectedAccelerator = InferenceAccelerator.cpu;
  // 가속 장치가 실패해 CPU 로 돌아갔는지 (다시 고르기 전까지 CPU)
  bool _hasFallenBackToCpu = false;
  // 가속 분석 표식 (테스트 빌드 기본값을 쓸 때만, 정식 빌드는 null)
  InferenceAcceleratorRunMarker? _runMarker;
  // 테스트 빌드 기본값 판정 (표식 읽기) 끝, 분석 시작 전에 기다림
  Future<void> _defaultApplied = Future<void>.value();
  // 이번 분석이 표식을 남겼는지
  bool _isRunMarked = false;

  /// 히트맵 세션이 실제로 쓰는 실행 장치 (고른 장치, 실패 뒤에는 CPU)
  InferenceAccelerator get activeAccelerator =>
      _hasFallenBackToCpu ? InferenceAccelerator.cpu : _selectedAccelerator;

  /// 개발자 도구에서 고름: CPU 복귀·끊김 표식 지움
  Future<void> select(InferenceAccelerator accelerator) async {
    _selectedAccelerator = accelerator;
    _hasFallenBackToCpu = false;
    await _writeMarker(
      (InferenceAcceleratorRunMarker marker) => marker.clear(),
    );
  }

  /// 테스트 빌드 기본값: 직전 실행이 가속 분석 중 꺼졌으면 CPU, 아니면 권장 장치
  void applyTestBuildDefault({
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

  /// 분석 시작 (첫 분석만): 기본값 판정 기다림 > 가속 장치면 표식
  Future<void> beginAnalysis() async {
    await _defaultApplied;
    if (activeAccelerator == InferenceAccelerator.cpu) return;
    _isRunMarked = true;
    final String acceleratorLabel = activeAccelerator.label;
    await _writeMarker(
      (InferenceAcceleratorRunMarker marker) =>
          marker.markRunning(acceleratorLabel),
    );
  }

  /// 분석 끝 (마지막 분석, 성공·실패·취소 공통): 표식 지움
  Future<void> endAnalysis() async {
    if (!_isRunMarked) return;
    _isRunMarked = false;
    await _writeMarker(
      (InferenceAcceleratorRunMarker marker) => marker.clear(),
    );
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
    try {
      await write(marker);
    } on Object catch (error) {
      AppLogger.warning(
        _logTag,
        'accelerator marker write failed',
        error: error,
      );
    }
  }

  static void _record(String line) {
    AppLogger.warning(_logTag, line);
    AnalysisTrace.noted(line);
  }
}
