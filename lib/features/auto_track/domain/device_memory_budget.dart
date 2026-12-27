/// 기기 메모리 읽기 1회 (#223): 원값(MB)과 그로부터 계산한 분석 예산(MB)
/// iOS: availableMegabytes = os_proc_available_memory (앱 한도까지 남은 양, 시뮬레이터 등은 0)
/// Android: availableMegabytes = MemoryInfo.availMem, thresholdMegabytes = MemoryInfo.threshold (이 아래면 시스템이 앱 정리 시작)
class DeviceMemoryBudget {
  const DeviceMemoryBudget({
    required this.platformName,
    this.availableMegabytes,
    this.physicalMegabytes,
    this.thresholdMegabytes,
    this.isLowMemory = false,
    this.memoryClassMegabytes,
    this.largeMemoryClassMegabytes,
    this.footprintMegabytes,
    this.thermalState,
    this.batteryTemperatureCelsius,
    this.cpuTimeMilliseconds,
  });

  /// 네이티브 응답 > 읽기 1회 (모르는 플랫폼·빈 응답은 null)
  static DeviceMemoryBudget? fromPlatformReply(Map<Object?, Object?>? reply) {
    final Object? platformName = reply?['platform'];
    if (reply == null || platformName is! String) return null;
    return DeviceMemoryBudget(
      platformName: platformName,
      availableMegabytes: _toInt(reply['availableMb']),
      physicalMegabytes: _toInt(reply['physicalMb']),
      thresholdMegabytes: _toInt(reply['thresholdMb']),
      isLowMemory: reply['isLowMemory'] == true,
      memoryClassMegabytes: _toInt(reply['memoryClassMb']),
      largeMemoryClassMegabytes: _toInt(reply['largeMemoryClassMb']),
      footprintMegabytes: _toInt(reply['footprintMb']),
      thermalState: _toInt(reply['thermalState']),
      batteryTemperatureCelsius: switch (reply['batteryTemperatureC']) {
        final num celsius => celsius.toDouble(),
        _ => null,
      },
      cpuTimeMilliseconds: _toInt(reply['cpuTimeMs']),
    );
  }

  // 플랫폼: ios, android
  static const String iosPlatformName = 'ios';
  static const String androidPlatformName = 'android';
  // iOS 한도를 모를 때(시뮬레이터) 물리 RAM 중 앱 몫으로 보는 비율
  static const double unknownLimitPhysicalShare = 0.5;

  final String platformName;
  final int? availableMegabytes;
  final int? physicalMegabytes;
  final int? thresholdMegabytes;
  final bool isLowMemory;
  // Android Java 힙 한도 (기록용: 분석 메모리는 대부분 네이티브라 예산 계산에는 안 씀)
  final int? memoryClassMegabytes;
  final int? largeMemoryClassMegabytes;
  // 앱이 지금 쓰는 메모리: iOS phys_footprint, Android 상주 크기(RSS). 기록용, 예산 계산에는 안 씀
  final int? footprintMegabytes;
  // 발열 단계 (iOS 0..3, Android 0..6, 클수록 뜨거움)
  final int? thermalState;
  // 배터리 온도 (Android 만), 앱이 지금까지 쓴 CPU 시간: 기록용
  final double? batteryTemperatureCelsius;
  final int? cpuTimeMilliseconds;

  /// 분석에 쓸 수 있는 예산 MB (모르면 null)
  /// iOS: 남은 한도 (0 이면 물리 RAM x 0.5), Android: 시스템 정리 문턱까지 남은 양 (lowMemory 면 0)
  int? get budgetMegabytes {
    final int? available = availableMegabytes;
    if (platformName == iosPlatformName) {
      if (available != null && available > 0) return available;
      final int? physical = physicalMegabytes;
      return physical == null
          ? null
          : (physical * unknownLimitPhysicalShare).round();
    }
    if (platformName == androidPlatformName) {
      if (isLowMemory) return 0;
      if (available == null) return null;
      final int remaining = available - (thresholdMegabytes ?? 0);
      return remaining < 0 ? 0 : remaining;
    }
    return null;
  }

  /// 기록용 요약 (현장 피드백)
  Map<String, Object?> toJson() => <String, Object?>{
    'platform': platformName,
    'budgetMb': budgetMegabytes,
    'availableMb': availableMegabytes,
    'physicalMb': physicalMegabytes,
    'thresholdMb': thresholdMegabytes,
    'isLowMemory': isLowMemory,
    'memoryClassMb': memoryClassMegabytes,
    'largeMemoryClassMb': largeMemoryClassMegabytes,
  };

  static int? _toInt(Object? replyField) =>
      replyField is num ? replyField.round() : null;
}

/// 기기 메모리 읽기·경고 받기 (플랫폼 채널 구현은 data 계층, 시험은 대역)
abstract interface class MemoryBudgetReader {
  /// 지금 메모리 (읽지 못하면 null)
  Future<DeviceMemoryBudget?> readMemoryBudget();

  /// 메모리 경고 받기 (source: iosMemoryWarning, androidTrimMemory:(수준), androidLowMemory)
  void listenMemoryWarnings(void Function(String source) onMemoryWarning);
}
