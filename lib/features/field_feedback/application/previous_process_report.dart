import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/ios_exit_diagnostics_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/ios_previous_exit_estimator.dart';
import 'package:ballpen_shot/features/field_feedback/data/app_log_file_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/last_analysis_file_store.dart';

/// 직전 프로세스 보고 (테스트 빌드 전용): 종료 사유 + 직전 프로세스 앱 로그 + 최근 분석 요약(프레임 읽기 지표), 피드백 묶음 debug.json 에 첨부
/// 시작 때 한 번 읽음 (못 읽은 값은 빠짐), iOS 진단은 늦게 오는 크래시 진단 때문에 보내기 직전 다시 읽음 (#224)
class PreviousProcessReport {
  PreviousProcessReport({
    required PreviousProcessExitReader exitReader,
    required AppLogFileStore logStore,
    required LastAnalysisFileStore lastAnalysisStore,
    IosExitDiagnosticsReader? iosDiagnosticsReader,
  }) : _exitReader = exitReader,
       _logStore = logStore,
       _lastAnalysisStore = lastAnalysisStore,
       _iosDiagnosticsReader = iosDiagnosticsReader;

  static const String _logTag = 'field feedback';

  final PreviousProcessExitReader _exitReader;
  final AppLogFileStore _logStore;
  final LastAnalysisFileStore _lastAnalysisStore;
  // iOS 에서만 있음 (Android 는 종료 사유를 시스템에서 바로 읽음)
  final IosExitDiagnosticsReader? _iosDiagnosticsReader;
  PreviousProcessExit _exit = PreviousProcessExit.unknown;
  Map<Object?, Object?>? _iosDiagnostics;
  List<String> _appLogLines = const <String>[];
  Map<String, Object?>? _lastAnalysis;

  /// 직전 종료 사유 읽기(iOS 는 진단 시작·읽기 포함) + 직전 로그·분석 요약 파일 넘겨받기 (로그·요약 저장이 시작되기 전에 불러야 함)
  Future<void> load() async {
    _exit = await _exitReader.read();
    await _iosDiagnosticsReader?.start();
    await refreshIosDiagnostics();
    try {
      _appLogLines = await _logStore.rotateAndReadPrevious();
    } catch (error) {
      AppLogger.warning(_logTag, 'previous app log read failed', error: error);
    }
    try {
      _lastAnalysis = await _lastAnalysisStore.rotateAndReadPrevious();
    } catch (error) {
      AppLogger.warning(_logTag, 'last analysis read failed', error: error);
    }
  }

  /// iOS 진단 다시 읽기 (MetricKit 크래시 진단이 시작 뒤 늦게 전달됨, iOS 아니면 아무것도 안 함)
  Future<void> refreshIosDiagnostics() async {
    final IosExitDiagnosticsReader? reader = _iosDiagnosticsReader;
    if (reader == null) return;
    _iosDiagnostics = await reader.read() ?? _iosDiagnostics;
  }

  /// debug.json previousProcess: 종료 사유(iOS 는 추정 포함) + 직전 프로세스 앱 로그 + 최근 분석 요약 (끝이 null 이면 분석 중 끊김)
  Map<String, Object?> toJson() => <String, Object?>{
    ..._exitJson,
    'appLog': _appLogLines,
    'lastAnalysis': _lastAnalysis,
  };

  /// 끊긴 현장 세션 마감 사건용 짧은 종료 사유 (#281): 분류·시스템 코드·종료 시각 (설명·스택 제외)
  Map<String, Object?> toExitSummaryJson() {
    final Map<String, Object?> exitJson = _exitJson;
    return <String, Object?>{
      for (final String key in _exitSummaryKeys) key: exitJson[key],
    };
  }

  static const List<String> _exitSummaryKeys = <String>[
    'exitReason',
    'rawReasonCode',
    'exitedAt',
  ];

  // 종료 사유 부분 (iOS 진단이 있으면 추정)
  Map<String, Object?> get _exitJson => switch (_iosDiagnostics) {
    final Map<Object?, Object?> diagnostics =>
      IosPreviousExitEstimator.toPreviousProcessJson(
        versionExit: _exit,
        diagnostics: diagnostics,
      ),
    null => _exit.toJson(),
  };
}
