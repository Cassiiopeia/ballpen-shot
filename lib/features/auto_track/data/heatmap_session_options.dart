import 'dart:io';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../domain/inference_accelerator.dart';

/// 실행 장치 > ORT 세션 옵션 값 (스레드 수, 실행 공급자 목록)
abstract final class HeatmapSessionOptions {
  /// 추론 스레드 수: XNNPACK 만 코어 수 (지정하지 않으면 XNNPACK 스레드 풀이 생기지 않아 1스레드), 그 외 ORT 기본
  static int? intraOpThreadsOf(InferenceAccelerator accelerator) =>
      accelerator == InferenceAccelerator.xnnpack
      ? Platform.numberOfProcessors
      : null;

  /// 실행 공급자 목록 (CPU 는 지정하지 않음: ORT 기본 경로)
  /// CoreML 은 플러그인 세션에 붙이지 않음 (MLProgram·고정 크기를 못 넘겨 빨라지지 않음 > CoreMlHeatmapSession)
  static List<OrtProvider>? providersOf(InferenceAccelerator accelerator) =>
      switch (accelerator) {
        InferenceAccelerator.cpu || InferenceAccelerator.coreMl => null,
        InferenceAccelerator.xnnpack => <OrtProvider>[
          OrtProvider.XNNPACK,
          OrtProvider.CPU,
        ],
        InferenceAccelerator.nnapi => <OrtProvider>[
          OrtProvider.NNAPI,
          OrtProvider.CPU,
        ],
      };
}
