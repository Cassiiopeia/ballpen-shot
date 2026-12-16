import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../application/device_optimization_probe.dart';
import '../domain/inference_accelerator.dart';
import 'core_ml_heatmap_session.dart';
import 'heatmap_session_options.dart';
import 'inference_accelerator_run_marker.dart';
import 'onnx_ball_model_runtime.dart';
import 'ort_single_output_runner.dart';

/// 비행 모델을 분석 세션과 따로 열어 재는 실행기: 입력은 코드로 만든 잔디·공 무늬 (영상·권한 불필요)
class OnnxDeviceOptimizationProbe implements DeviceOptimizationProbe {
  // 잴 입력 한 변: 비행 모델 호출 상자 분포(256x256 21%, 576x576 15%, 나머지 직사각형 448~576) 대표 4건
  // 12 mini 실측: 이 묶음 CoreML -26%, 영상 전체 -18% (작은 상자만 재면 CoreML 이 느려 보임)
  static const List<int> inputSides = <int>[256, 256, 448, 576];

  final OnnxRuntime _onnxRuntime = OnnxRuntime();
  OrtSession? _session;
  CoreMlHeatmapSession? _coreMlSession;

  @override
  List<InferenceAccelerator> get candidates =>
      InferenceAccelerator.measuredCandidates(isIos: Platform.isIOS);

  @override
  int get inputCount => inputSides.length;

  @override
  bool get isAnalyzing => OnnxBallModelRuntime.shared.isAnalyzing;

  @override
  Future<Float32List> run(
    InferenceAccelerator accelerator,
    int inputIndex,
  ) async {
    final int side = inputSides[inputIndex];
    final Float32List frames = _createFrames(side);
    if (accelerator == InferenceAccelerator.coreMl) {
      return (_coreMlSession ??= CoreMlHeatmapSession(
        modelAsset: OnnxBallModelRuntime.fixedFlightModelAsset,
        side: OnnxBallModelRuntime.fixedFlightModelSide,
      )).predict(frames, height: side, width: side);
    }
    final OrtSession session = _session ??= await _onnxRuntime
        .createSessionFromAsset(
          OnnxBallModelRuntime.flightModelAsset,
          options: OrtSessionOptions(
            intraOpNumThreads: HeatmapSessionOptions.intraOpThreadsOf(
              accelerator,
            ),
            sessionConfigs: OnnxBallModelRuntime.sessionConfigs,
            providers: HeatmapSessionOptions.providersOf(accelerator),
          ),
        );
    return OrtSingleOutputRunner.run(
      session,
      OnnxBallModelRuntime.framesInputName,
      frames,
      <int>[1, 9, side, side],
      OnnxBallModelRuntime.heatmapOutputName,
    );
  }

  @override
  Future<void> close(InferenceAccelerator accelerator) async {
    if (accelerator == InferenceAccelerator.coreMl) {
      await _coreMlSession?.close();
      _coreMlSession = null;
      return;
    }
    final OrtSession? session = _session;
    _session = null;
    await session?.close();
  }

  @override
  Future<void> apply(InferenceAccelerator accelerator) async {
    if (accelerator == InferenceAccelerator.cpu) {
      return OnnxBallModelRuntime.shared.selectAccelerator(accelerator);
    }
    OnnxBallModelRuntime.shared.applyChosenAccelerator(
      accelerator,
      InferenceAcceleratorRunMarker.inApplicationSupport(),
    );
  }

  /// 3프레임 x RGB: 세로 농담 위에 프레임마다 조금씩 움직이는 밝은 점 (항상 같은 값)
  static Float32List _createFrames(int side) {
    final Float32List frames = Float32List(9 * side * side);
    for (int channel = 0; channel < 9; channel++) {
      final int frame = channel ~/ 3;
      final int ballX = side ~/ 2 + frame * 6;
      final int ballY = side ~/ 2 - frame * 4;
      for (int y = 0; y < side; y++) {
        final double grass = 0.25 + 0.4 * y / side + 0.03 * (channel % 3);
        for (int x = 0; x < side; x++) {
          final int distance = math.max((x - ballX).abs(), (y - ballY).abs());
          frames[(channel * side + y) * side + x] = distance <= 2 ? 1 : grass;
        }
      }
    }
    return frames;
  }
}
