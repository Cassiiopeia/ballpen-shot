import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_log.dart';
import 'package:ballpen_shot/features/auto_track/data/onnx_ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';
import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';

final devInferenceAcceleratorProvider =
    NotifierProvider<DevInferenceAcceleratorNotifier, InferenceAccelerator>(
      DevInferenceAcceleratorNotifier.new,
    );

/// 개발자 도구 추론 실행 장치 (#320): 고르면 공유 모델 실행기에 적용 (저장하지 않음: 앱을 다시 켜면 첫 실행 측정이 고른 값)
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

/// 마지막 분석 실행 장치·걸린 시간 한 줄: "CoreML · 42.1초" (학습 모델 경로가 아니면 장치 자리에 규칙 방식, 끝나지 않았으면 시간 없음)
String? describeLastAnalysisInference() {
  final AnalysisJudgement? judgement = AnalysisJudgementLog.latest;
  if (judgement == null) return null;
  final String acceleratorText = judgement.inferenceAcceleratorLabel ?? '규칙 방식';
  final int? totalMilliseconds = judgement.stageMilliseconds['total'];
  if (totalMilliseconds == null) return acceleratorText;
  final String seconds = (totalMilliseconds / Duration.millisecondsPerSecond)
      .toStringAsFixed(1);
  return '$acceleratorText · $seconds초';
}
