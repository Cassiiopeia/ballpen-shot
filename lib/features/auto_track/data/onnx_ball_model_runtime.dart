import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../domain/ball_model_runtime.dart';

/// 앱 번들 ONNX 모델 실행 (flutter_onnxruntime, 추론은 네이티브 백그라운드 스레드)
/// 히트맵 모델은 시드 3개 세션을 차례로 실행해 평균 (원본: M5 동결 frozen/, 시드 평균 = torch.stack(...).mean(0))
/// 세션은 처음 쓸 때 한 번 만들고 앱 수명 동안 유지. 실패는 호출자에게 그대로 던짐 (규칙 방식으로 물러남)
class OnnxBallModelRuntime implements BallModelRuntime {
  OnnxBallModelRuntime._();

  static final OnnxBallModelRuntime shared = OnnxBallModelRuntime._();

  // 앱 번들 모델 경로 (pubspec assets/models/, 원본 F/model_b_heatmap/frozen: 어드레스 v1·비행 fv3 train_all step 2000 시드 0·1·2)
  // 어드레스는 동결본의 입력 크기 선언만 가변으로 바꾼 사본 (노드·가중치 동일)
  static const List<String> addressModelAssets = <String>[
    'assets/models/address_v1_seed0.onnx',
    'assets/models/address_v1_seed1.onnx',
    'assets/models/address_v1_seed2.onnx',
  ];
  static const List<String> flightModelAssets = <String>[
    'assets/models/flight_fv3_seed0.onnx',
    'assets/models/flight_fv3_seed1.onnx',
    'assets/models/flight_fv3_seed2.onnx',
  ];
  static const String soundModelAsset = 'assets/models/impact_sound.onnx';
  // 입출력 이름 (동결 내보내기 freeze_export.py: frames > heatmap(시그모이드 확률), visibility(쓰지 않음))
  static const String framesInputName = 'frames';
  static const String heatmapOutputName = 'heatmap';
  static const String logMelInputName = 'log_mel';
  static const String scoreOutputName = 'score';
  // log-mel 입력 모양 [1, 1, 시간 64, mel 40]
  static const List<int> logMelShape = <int>[1, 1, 64, 40];
  // SME 지원 기기에서 입력 크기가 계속 바뀌면 메모리가 늘어나는 KleidiAI 경로 끔
  static const Map<String, String> _sessionConfigs = <String, String>{
    'mlas.disable_kleidiai': '1',
  };

  final OnnxRuntime _onnxRuntime = OnnxRuntime();
  final Map<String, Future<OrtSession>> _sessions =
      <String, Future<OrtSession>>{};

  /// 스레드 수는 지정하지 않음 (ORT 기본 = 기기 코어 수 기준)
  @override
  String get threadSettingLabel =>
      'ortIntraOpThreads=default processors=${Platform.numberOfProcessors}';

  @override
  Future<Float32List> predictHeatmap(
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  }) async {
    final List<String> assets = switch (kind) {
      BallHeatmapModelKind.address => addressModelAssets,
      BallHeatmapModelKind.flight => flightModelAssets,
    };
    final List<int> shape = <int>[1, 9, height, width];
    final Float32List sum = Float32List(height * width);
    for (final String asset in assets) {
      final Float32List heatmap = await _runSingle(
        await _sessionOf(asset),
        framesInputName,
        frames,
        shape,
        heatmapOutputName,
      );
      // float32 누적 (원본 float32 평균과 같은 반올림)
      for (int index = 0; index < sum.length; index++) {
        sum[index] += heatmap[index];
      }
    }
    for (int index = 0; index < sum.length; index++) {
      sum[index] /= assets.length;
    }
    return sum;
  }

  @override
  Future<double> scoreImpactSound(Float32List logMel) async {
    final OrtSession session = await _sessionOf(soundModelAsset);
    final Float32List score = await _runSingle(
      session,
      logMelInputName,
      logMel,
      logMelShape,
      scoreOutputName,
    );
    return score.first;
  }

  /// 처음이면 앱 번들에서 세션 생성 (실패한 세션은 다음 호출에 다시 시도)
  Future<OrtSession> _sessionOf(String asset) {
    final Future<OrtSession> pending = _sessions[asset] ??= _onnxRuntime
        .createSessionFromAsset(
          asset,
          options: OrtSessionOptions(sessionConfigs: _sessionConfigs),
        );
    return pending.catchError((Object error) {
      _sessions.remove(asset);
      throw error;
    });
  }

  /// 입력 1개 > 지정 출력 1개 float32 (입출력 텐서는 성공·실패 공통 전부 해제)
  Future<Float32List> _runSingle(
    OrtSession session,
    String inputName,
    Float32List input,
    List<int> shape,
    String outputName,
  ) async {
    final OrtValue inputValue = await OrtValue.fromList(input, shape);
    Map<String, OrtValue> outputs = <String, OrtValue>{};
    try {
      outputs = await session.run(<String, OrtValue>{inputName: inputValue});
      final List<dynamic> flattened = await outputs[outputName]!
          .asFlattenedList();
      return flattened is Float32List
          ? flattened
          : Float32List.fromList(<double>[
              for (final dynamic element in flattened) (element as num).toDouble(),
            ]);
    } finally {
      await inputValue.dispose();
      for (final OrtValue output in outputs.values) {
        await output.dispose();
      }
    }
  }
}
