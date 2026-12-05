import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/field_feedback/data/app_log_file_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/last_analysis_file_store.dart';

/// 직전 프로세스 보고 (테스트 빌드 전용): 종료 사유 + 직전 프로세스 앱 로그 + 최근 분석 요약(프레임 읽기 지표), 피드백 묶음 debug.json 에 첨부
/// 시작 때 한 번 읽음 (못 읽은 값은 빠짐)
class PreviousProcessReport {
  PreviousProcessReport({
    required PreviousProcessExitReader exitReader,
    required AppLogFileStore logStore,
    required LastAnalysisFileStore lastAnalysisStore,
  }) : _exitReader = exitReader,
       _logStore = logStore,
       _lastAnalysisStore = lastAnalysisStore;

  static const String _logTag = 'field feedback';

  final PreviousProcessExitReader _exitReader;
  final AppLogFileStore _logStore;
  final LastAnalysisFileStore _lastAnalysisStore;
  PreviousProcessExit _exit = PreviousProcessExit.unknown;
  List<String> _appLogLines = const <String>[];
  Map<String, Object?>? _lastAnalysis;

  /// 직전 종료 사유 읽기 + 직전 로그·분석 요약 파일 넘겨받기 (로그·요약 저장이 시작되기 전에 불러야 함)
  Future<void> load() async {
    _exit = await _exitReader.read();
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

  /// debug.json previousProcess: 종료 사유 + 직전 프로세스 앱 로그 + 최근 분석 요약 (끝이 null 이면 분석 중 끊김)
  Map<String, Object?> toJson() => <String, Object?>{
    ..._exit.toJson(),
    'appLog': _appLogLines,
    'lastAnalysis': _lastAnalysis,
  };
}
