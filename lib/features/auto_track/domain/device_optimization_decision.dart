import 'dart:typed_data';

import 'heatmap_output_comparison.dart';
import 'inference_accelerator.dart';

/// 장치 하나의 측정 결과: 준비 뒤 추론 시간 합, 입력별 히트맵
typedef AcceleratorMeasurement = ({
  int totalMicroseconds,
  List<Float32List> heatmaps,
});

/// 측정값 > 쓸 장치: 가속 장치가 분명히 빠르고 앱이 읽는 출력(봉우리 위치·확률)이 CPU 와 같을 때만 가속, 그 외 CPU
abstract final class DeviceOptimizationDecision {
  // 분명히 빠름: CPU 시간의 85% 이하 (15% 이상 단축)
  static const double requiredTimeRatio = 0.85;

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

  /// 입력별 비교 (개수가 다르면 하나도 같지 않음)
  static List<HeatmapComparison> compareOutputs(
    List<Float32List> expected,
    List<Float32List> actual,
  ) {
    if (expected.length != actual.length) {
      return <HeatmapComparison>[
        HeatmapOutputComparison.compare(Float32List(0), Float32List(0)),
      ];
    }
    return <HeatmapComparison>[
      for (int input = 0; input < expected.length; input++)
        HeatmapOutputComparison.compare(expected[input], actual[input]),
    ];
  }

  static bool _isSameOutput(
    List<Float32List> expected,
    List<Float32List> actual,
  ) => compareOutputs(
    expected,
    actual,
  ).every((HeatmapComparison comparison) => comparison.isSame);
}
