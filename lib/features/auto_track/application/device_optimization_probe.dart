import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';

/// 첫 실행 측정이 쓰는 실행기: 분석 세션과 따로 만든 세션으로 앱에 든 작은 입력을 추론
abstract interface class DeviceOptimizationProbe {
  /// CPU 와 비교할 가속 장치 (비면 측정 없이 CPU)
  List<InferenceAccelerator> get candidates;

  int get inputCount;

  /// 지금 분석이 도는 중인지 (겹치면 시간이 틀어져 멈춤)
  bool get isAnalyzing;

  /// 입력 1개 추론 (세션이 없으면 만듦, 실패는 그대로 던짐)
  Future<Float32List> run(InferenceAccelerator accelerator, int inputIndex);

  /// 장치의 세션 닫기
  Future<void> close(InferenceAccelerator accelerator);

  /// 고른 가속 장치를 분석에 적용 (CPU 면 분석을 CPU 로 되돌림)
  Future<void> apply(InferenceAccelerator accelerator);
}
