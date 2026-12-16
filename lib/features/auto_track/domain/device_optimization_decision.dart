import 'dart:typed_data';

import 'inference_accelerator.dart';

/// 장치 하나의 측정 결과: 준비 뒤 추론 시간 합, 입력별 히트맵
typedef AcceleratorMeasurement = ({
  int totalMicroseconds,
  List<Float32List> heatmaps,
});

/// 측정값 > 쓸 장치: 가속 장치가 분명히 빠르고 출력이 CPU 와 같을 때만 가속, 그 외 CPU
abstract final class DeviceOptimizationDecision {
  // 분명히 빠름: CPU 시간의 85% 이하 (15% 이상 단축)
  static const double requiredTimeRatio = 0.85;
  // 같은 출력: 화소 확률 차 0.01 이하 (GPU 와 CPU 의 부동소수점 차 허용)
  static const double maximumProbabilityDifference = 0.01;

  static InferenceAccelerator choose({
    required AcceleratorMeasurement cpu,
    required Map<InferenceAccelerator, AcceleratorMeasurement> candidates,
  }) {
    InferenceAccelerator chosen = InferenceAccelerator.cpu;
    double fastest = cpu.totalMicroseconds * requiredTimeRatio;
    for (final MapEntry<InferenceAccelerator, AcceleratorMeasurement> entry
        in candidates.entries) {
      if (entry.value.totalMicroseconds <= fastest &&
          _isSameOutput(cpu.heatmaps, entry.value.heatmaps)) {
        chosen = entry.key;
        fastest = entry.value.totalMicroseconds.toDouble();
      }
    }
    return chosen;
  }

  static bool _isSameOutput(
    List<Float32List> expected,
    List<Float32List> actual,
  ) {
    if (expected.length != actual.length) return false;
    for (int input = 0; input < expected.length; input++) {
      if (expected[input].length != actual[input].length) return false;
      for (int pixel = 0; pixel < expected[input].length; pixel++) {
        // NaN 은 비교가 거짓이라 같지 않음으로 판정
        if (!((expected[input][pixel] - actual[input][pixel]).abs() <=
            maximumProbabilityDifference)) {
          return false;
        }
      }
    }
    return true;
  }
}
