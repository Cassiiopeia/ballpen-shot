import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/domain/device_memory_budget.dart';

/// 분석 한 건의 기기 상태 기록: 단계가 바뀔 때만 읽음 > 한 줄 요약
/// 값 3개: 발열 단계(바뀐 값만), 배터리 온도(처음>끝, Android), 앱 CPU 시간(전체와 단계별)
/// 기록용이라 분석에 영향 없음: 읽기 실패·무응답은 삼키고 그 분석에서는 더 읽지 않음
class AnalysisDeviceTrace {
  AnalysisDeviceTrace(this._readDeviceStatus);

  // 읽기 1회 대기 상한
  static const Duration readTimeout = Duration(seconds: 1);

  final Future<DeviceMemoryBudget?> Function() _readDeviceStatus;
  bool _isReadingDisabled = false;
  final List<int> _thermalStates = <int>[];
  final Map<String, int> _stageCpuMilliseconds = <String, int>{};
  double? _firstTemperature;
  double? _lastTemperature;
  int? _firstCpuMilliseconds;
  int? _lastCpuMilliseconds;

  /// 지금 값 읽기 > 누적, 지금까지의 CPU 시간 반환 (읽지 못하면 null)
  Future<int?> sample() async {
    final DeviceMemoryBudget? status = await _readSafely();
    if (status == null) return null;
    final int? thermalState = status.thermalState;
    if (thermalState != null && _thermalStates.lastOrNull != thermalState) {
      _thermalStates.add(thermalState);
    }
    final double? temperature = status.batteryTemperatureCelsius;
    _firstTemperature ??= temperature;
    _lastTemperature = temperature ?? _lastTemperature;
    final int? cpuMilliseconds = status.cpuTimeMilliseconds;
    _firstCpuMilliseconds ??= cpuMilliseconds;
    _lastCpuMilliseconds = cpuMilliseconds ?? _lastCpuMilliseconds;
    return cpuMilliseconds;
  }

  Future<DeviceMemoryBudget?> _readSafely() async {
    if (_isReadingDisabled) return null;
    try {
      return await _readDeviceStatus().timeout(readTimeout);
    } catch (error) {
      _isReadingDisabled = true;
      AppLogger.warning('device trace', 'read failed', error: error);
      return null;
    }
  }

  /// 단계 끝: 읽기 > 그 단계에서 쓴 CPU 시간 누적
  Future<void> finishStage(String stageName, int? cpuAtStart) async {
    final int? cpuAtEnd = await sample();
    if (cpuAtStart == null || cpuAtEnd == null) return;
    _stageCpuMilliseconds[stageName] =
        (_stageCpuMilliseconds[stageName] ?? 0) + cpuAtEnd - cpuAtStart;
  }

  /// 예: thermal=0>2 batteryC=30.1>35.4 cpuMs=812000 stageCpuMs=info:40,model:640000 (읽은 값이 없으면 null)
  String? describe() {
    final int? firstCpu = _firstCpuMilliseconds;
    final int? lastCpu = _lastCpuMilliseconds;
    final List<String> parts = <String>[
      if (_thermalStates.isNotEmpty) 'thermal=${_thermalStates.join('>')}',
      if (_firstTemperature != null)
        'batteryC=$_firstTemperature>$_lastTemperature',
      if (firstCpu != null && lastCpu != null) 'cpuMs=${lastCpu - firstCpu}',
      if (_stageCpuMilliseconds.isNotEmpty)
        'stageCpuMs=${_stageCpuMilliseconds.entries.map((MapEntry<String, int> stage) => '${stage.key}:${stage.value}').join(',')}',
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }
}
