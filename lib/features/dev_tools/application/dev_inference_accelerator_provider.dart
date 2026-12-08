import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/data/onnx_ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';

final devInferenceAcceleratorProvider =
    NotifierProvider<DevInferenceAcceleratorNotifier, InferenceAccelerator>(
      DevInferenceAcceleratorNotifier.new,
    );

/// 개발자 도구 추론 실행 장치 (#320): 고르면 공유 모델 실행기에 적용 (저장하지 않음: 앱을 다시 켜면 CPU)
class DevInferenceAcceleratorNotifier extends Notifier<InferenceAccelerator> {
  @override
  InferenceAccelerator build() => OnnxBallModelRuntime.shared.activeAccelerator;

  Future<void> select(InferenceAccelerator accelerator) async {
    state = accelerator;
    await OnnxBallModelRuntime.shared.selectAccelerator(accelerator);
    AppLogger.info(
      'dev analysis',
      'inference accelerator : ${accelerator.label}',
    );
  }
}
