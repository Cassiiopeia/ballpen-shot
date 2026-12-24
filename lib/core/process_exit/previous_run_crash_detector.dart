import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/process_exit/ios_exit_diagnostics_reader.dart';
import 'package:ballpen_shot/core/process_exit/ios_previous_exit_estimator.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_log_store.dart';

/// 직전 실행 크래시 감지 (정식·테스트 빌드 공통): 종료 사유(iOS 는 진단 추정) + 직전 실행 로그 > 크래시 기록 또는 null
/// 크래시·ANR(crash), 메모리 부족 종료(lowMemory), 앞 화면 분석 중 끊김(iOS 추정)만 기록, 앱 업데이트·사용자 종료·그 외는 null
class PreviousRunCrashDetector {
  PreviousRunCrashDetector({
    required Future<PreviousProcessExit> Function() readPreviousExit,
    required PreviousRunLogStore logStore,
    IosExitDiagnosticsReader? iosDiagnosticsReader,
    void Function()? onPreviousLogRotated,
    Future<void> Function(Map<String, Object?> previousProcess)?
    onPreviousProcess,
    Duration iosDiagnosticsRereadInterval = const Duration(seconds: 2),
  }) : _readPreviousExit = readPreviousExit,
       _logStore = logStore,
       _iosDiagnosticsReader = iosDiagnosticsReader,
       _onPreviousLogRotated = onPreviousLogRotated,
       _onPreviousProcess = onPreviousProcess,
       _iosDiagnosticsRereadInterval = iosDiagnosticsRereadInterval;

  static const String _logTag = 'previous run crash';
  // 종료 사유 이름: Android ApplicationExitInfo 분류 + iOS 추정 (previous_process_exit.dart, ios_previous_exit_estimator.dart)
  static const String _crashReasonName = 'crash';
  static const Set<String> _memoryKillReasonNames = <String>{'lowMemory'};
  // iOS 추정: 앞 화면에서 분석 중 끊김 (lowMemoryLikely 는 옛 저장 값)
  static const Set<String> _analysisInterruptedReasonNames = <String>{
    'interruptedWhileAnalyzing',
    'lowMemoryLikely',
  };
  // iOS 크래시 진단 요약 키: 한 줄 값으로 적는 것 (ios ProcessExitChannel.swift summarizeCrash 와 같아야 함)
  static const List<String> _iosCrashScalarKeys = <String>[
    'terminationReason',
    'signal',
    'exceptionType',
    'exceptionCode',
  ];
  static const String _iosCrashCallStackKey = 'callStack';
  // iOS 크래시 진단을 다시 읽는 최대 횟수 (2초 간격, 약 30초)
  static const int _iosDiagnosticsRereadCount = 15;

  final Future<PreviousProcessExit> Function() _readPreviousExit;
  final PreviousRunLogStore _logStore;
  // iOS 에서만 있음 (Android 는 종료 사유를 시스템에서 바로 읽음)
  final IosExitDiagnosticsReader? _iosDiagnosticsReader;
  // 직전 로그를 넘겨받은 직후 호출 (지금 실행 로그 저장 시작용)
  final void Function()? _onPreviousLogRotated;
  // 판정에 쓴 직전 종료 모양 (크래시가 아니어도 알림)
  final Future<void> Function(Map<String, Object?> previousProcess)?
  _onPreviousProcess;
  final Duration _iosDiagnosticsRereadInterval;

  /// 종료 사유 읽기 > 직전 로그 넘겨받기 > 진단 기다리기(iOS) > 크래시 판정 (실행당 한 번, 로그 파일 넘기기가 들어 있어 두 번 부르면 직전 로그를 잃음)
  Future<PreviousRunCrash?> detect() async {
    final PreviousProcessExit exit = await _readPreviousExit();
    // 로그 넘기기 먼저 (진단을 기다리는 동안의 지금 실행 로그도 저장)
    final List<String> logLines = await _rotateAndReadPreviousLog();
    _onPreviousLogRotated?.call();
    final Map<String, Object?> previousProcess = await _buildPreviousProcess(
      exit,
    );
    await _onPreviousProcess?.call(previousProcess);
    final PreviousRunCrash? crash = classify(previousProcess, logLines);
    AppLogger.info(
      _logTag,
      'detected : reason=${previousProcess['exitReason']}'
      ' isCrash=${crash != null}',
    );
    return crash;
  }

  /// previousProcess 모양(종료 사유 키 모음) > 크래시 기록 (크래시·메모리 종료·분석 중 끊김이 아니면 null)
  static PreviousRunCrash? classify(
    Map<String, Object?> previousProcess,
    List<String> logLines,
  ) {
    final Object? reasonName = previousProcess['exitReason'];
    final PreviousRunCrashKind? kind = switch (reasonName) {
      _crashReasonName => PreviousRunCrashKind.crash,
      final String name when _memoryKillReasonNames.contains(name) =>
        PreviousRunCrashKind.memoryKill,
      final String name when _analysisInterruptedReasonNames.contains(name) =>
        PreviousRunCrashKind.analysisInterrupted,
      _ => null,
    };
    if (kind == null) return null;
    final Object? exitedAt = previousProcess['exitedAt'];
    final Object? lifecycleChangedAt =
        previousProcess['lastLifecycleChangedAt'];
    final Object? description = previousProcess['description'];
    final Object? occurredAt = exitedAt ?? lifecycleChangedAt;
    final String? occurredAtText = occurredAt is String ? occurredAt : null;
    return PreviousRunCrash(
      kind: kind,
      reasonName: reasonName! as String,
      fingerprint: '$reasonName|${occurredAtText ?? 'unrecorded'}',
      description: description is String ? description : null,
      occurredAtText: occurredAtText,
      crashTrace: _readCrashTrace(previousProcess),
      logLines: logLines,
    );
  }

  /// Android 는 시스템 응답 그대로, iOS 는 앱 버전 비교 + 진단 채널 응답으로 추정
  Future<Map<String, Object?>> _buildPreviousProcess(
    PreviousProcessExit exit,
  ) async {
    final IosExitDiagnosticsReader? iosReader = _iosDiagnosticsReader;
    if (iosReader == null) return exit.toJson();
    await iosReader.start();
    final Map<Object?, Object?>? diagnostics = await _readIosDiagnostics(
      iosReader,
      isAppVersionChanged:
          exit.reason == PreviousProcessExitReason.packageUpdated,
    );
    if (diagnostics == null) return exit.toJson();
    return IosPreviousExitEstimator.toPreviousProcessJson(
      versionExit: exit,
      diagnostics: diagnostics,
    );
  }

  /// MetricKit 크래시 진단은 구독 뒤에 늦게 도착 > 올 때까지 다시 읽음 (버전이 바뀐 실행은 판정에 안 써 한 번만)
  Future<Map<Object?, Object?>?> _readIosDiagnostics(
    IosExitDiagnosticsReader iosReader, {
    required bool isAppVersionChanged,
  }) async {
    Map<Object?, Object?>? diagnostics = await iosReader.read();
    if (isAppVersionChanged) return diagnostics;
    for (int count = 0; count < _iosDiagnosticsRereadCount; count++) {
      if (diagnostics?[IosPreviousExitEstimator.metricKitCrashKey] != null) {
        break;
      }
      await Future<void>.delayed(_iosDiagnosticsRereadInterval);
      diagnostics = await iosReader.read();
    }
    return diagnostics;
  }

  Future<List<String>> _rotateAndReadPreviousLog() async {
    try {
      return await _logStore.rotateAndReadPrevious();
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'previous log read failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      return const <String>[];
    }
  }

  // Android 스택 글 또는 iOS 크래시 진단 요약 글 (없으면 null)
  static String? _readCrashTrace(Map<String, Object?> previousProcess) {
    final Object? androidTrace = previousProcess['crashTrace'];
    if (androidTrace is String) return androidTrace;
    final Object? iosCrash = previousProcess['metricKitCrash'];
    if (iosCrash is! Map) return null;
    final List<String> lines = <String>[
      for (final String key in _iosCrashScalarKeys)
        if (iosCrash[key] != null) '$key: ${iosCrash[key]}',
    ];
    final Object? callStack = iosCrash[_iosCrashCallStackKey];
    if (callStack is List) {
      lines.addAll(callStack.map((Object? frame) => '$frame'));
    }
    return lines.isEmpty ? null : lines.join('\n');
  }
}
