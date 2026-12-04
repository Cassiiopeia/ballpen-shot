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
  // 세션 설정 3개: KleidiAI 끔(SME 기기에서 입력 크기가 바뀌면 메모리 증가),
  // 스레드 바쁜 대기 끔(intra·inter: 프레임 디코드·정렬 isolate 와 코어를 다툴 때 대기 스레드가 CPU 를 잡아 추론이 수 배 느려짐, #166)
  static const Map<String, String> _sessionConfigs = <String, String>{
    'mlas.disable_kleidiai': '1',
    'session.intra_op.allow_spinning': '0',
    'session.inter_op.allow_spinning': '0',
  };

  final OnnxRuntime _onnxRuntime = OnnxRuntime();
  final Map<String, Future<OrtSession>> _sessions =
      <String, Future<OrtSession>>{};

  /// 스레드 수는 지정하지 않음 (ORT 기본 = 기기 코어 수 기준), 바쁜 대기 끔
  @override
  String get threadSettingLabel =>
      'ortIntraOpThreads=default spinning=off processors=${Platform.numberOfProcessors}';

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
    // 입력 텐서는 한 번만 만들어 시드 3개가 같이 씀 (채널 복사 1회)
    final OrtValue inputValue = await OrtValue.fromList(frames, shape);
    try {
      for (final String asset in assets) {
        final Float32List heatmap = await _runWithInput(
          await _sessionOf(asset),
          framesInputName,
          inputValue,
          heatmapOutputName,
        );
        // float32 누적 (원본 float32 평균과 같은 반올림)
        for (int index = 0; index < sum.length; index++) {
          sum[index] += heatmap[index];
        }
      }
    } finally {
      await inputValue.dispose();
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

  /// 입력 1개 > 지정 출력 1개 float32 (입력 텐서는 성공·실패 공통 해제)
  Future<Float32List> _runSingle(
    OrtSession session,
    String inputName,
    Float32List input,
    List<int> shape,
    String outputName,
  ) async {
    final OrtValue inputValue = await OrtValue.fromList(input, shape);
    try {
      return await _runWithInput(session, inputName, inputValue, outputName);
    } finally {
      await inputValue.dispose();
    }
  }

  /// 만들어 둔 입력 텐서 > 지정 출력 1개 float32 (출력 텐서는 성공·실패 공통 전부 해제)
  Future<Float32List> _runWithInput(
    OrtSession session,
    String inputName,
    OrtValue inputValue,
    String outputName,
  ) async {
    Map<String, OrtValue> outputs = <String, OrtValue>{};
    try {
      outputs = await session.run(<String, OrtValue>{inputName: inputValue});
      final List<dynamic> flattened = await outputs[outputName]!
          .asFlattenedList();
      return flattened is Float32List
          ? flattened
          : Float32List.fromList(<double>[
              for (final dynamic element in flattened)
                (element as num).toDouble(),
            ]);
    } finally {
      for (final OrtValue output in outputs.values) {
        await output.dispose();
      }
    }
  }
}
