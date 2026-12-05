import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../domain/ball_model_runtime.dart';

/// 앱 번들 ONNX 모델 실행 (flutter_onnxruntime, 추론은 네이티브 백그라운드 스레드)
/// 히트맵 모델은 시드 3개 평균을 한 그래프로 합친 모델 1개 = 세션 1개 (원본: M5 동결 frozen/, 시드 평균 = torch.stack(...).mean(0), #205)
/// 히트맵 세션은 분석 1건 동안 유지, 쓰는 분석이 없으면 닫아 ORT 메모리 영역 반환 (#205). 소리 세션은 작아 앱 수명 동안 유지
/// 실패는 호출자에게 그대로 던짐 (규칙 방식으로 물러남)
class OnnxBallModelRuntime implements BallModelRuntime {
  OnnxBallModelRuntime._();

  static final OnnxBallModelRuntime shared = OnnxBallModelRuntime._();

  // 앱 번들 모델 경로 (pubspec assets/models/): 어드레스 v1·비행 fv3 train_all step 2000 시드 0·1·2 평균 그래프
  // 생성: tool/models/merge_heatmap_seed_models.py (원본 F/model_b_heatmap/frozen)
  static const String addressModelAsset =
      'assets/models/address_v1_seed_mean.onnx';
  static const String flightModelAsset =
      'assets/models/flight_fv3_seed_mean.onnx';
  static const String soundModelAsset = 'assets/models/impact_sound.onnx';
  // 입출력 이름 (동결 내보내기 freeze_export.py: frames > heatmap(시그모이드 확률))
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
  // 히트맵 세션을 쓰는 중인 분석 수 (0 이 되면 히트맵 세션 닫음)
  int _heatmapUserCount = 0;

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
    final String asset = switch (kind) {
      BallHeatmapModelKind.address => addressModelAsset,
      BallHeatmapModelKind.flight => flightModelAsset,
    };
    return _runSingle(await _sessionOf(asset), framesInputName, frames, <int>[
      1,
      9,
      height,
      width,
    ], heatmapOutputName);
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

  /// 분석 1건 동안 히트맵 세션 유지 > 끝나면(성공·실패·취소 공통) 다른 분석이 안 쓰면 닫음
  @override
  Future<T> useHeatmapSessions<T>(Future<T> Function() analysis) async {
    _heatmapUserCount++;
    try {
      return await analysis();
    } finally {
      _heatmapUserCount--;
      if (_heatmapUserCount == 0) await _closeHeatmapSessions();
    }
  }

  /// 히트맵 세션 닫기 (실패한 생성·닫기는 무시, 다음 분석이 다시 만듦)
  Future<void> _closeHeatmapSessions() async {
    for (final String asset in <String>[addressModelAsset, flightModelAsset]) {
      final Future<OrtSession>? pending = _sessions.remove(asset);
      if (pending == null) continue;
      try {
        await (await pending).close();
      } on Object {
        // 만들다 실패한 세션·이미 닫힌 세션은 정리할 것 없음
      }
    }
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
