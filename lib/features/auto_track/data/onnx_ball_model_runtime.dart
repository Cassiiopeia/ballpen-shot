import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import '../domain/analysis_trace.dart';
import '../domain/ball_model_runtime.dart';
import '../domain/inference_accelerator.dart';

/// 앱 번들 ONNX 모델 실행 (flutter_onnxruntime, 추론은 네이티브 백그라운드 스레드)
/// 히트맵 모델은 시드 3개 평균을 한 그래프로 합친 모델 1개 = 세션 1개 (원본: M5 동결 frozen/, 시드 평균 = torch.stack(...).mean(0), #205)
/// 히트맵 세션은 분석 1건 동안 유지, 쓰는 분석이 없으면 닫아 ORT 메모리 영역 반환 (#205). 소리 세션은 작아 앱 수명 동안 유지
/// 히트맵 세션 실행 장치는 고른 값(기본 CPU, #320), 가속 장치 실패는 CPU 로 바꿔 1회 다시 실행, CPU 실패는 호출자에게 그대로 던짐 (규칙 방식으로 물러남)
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
  static const String _logTag = 'ball model runtime';
  // 현장 기록 메모 줄 머리글: "inference accelerator : XNNPACK" (가속 장치 실패는 "... failed > CPU : 원인")
  static const String acceleratorNotePrefix = 'inference accelerator : ';

  final OnnxRuntime _onnxRuntime = OnnxRuntime();
  final Map<String, Future<OrtSession>> _sessions =
      <String, Future<OrtSession>>{};
  // 히트맵 세션을 쓰는 중인 분석 수 (0 이 되면 히트맵 세션 닫음)
  int _heatmapUserCount = 0;
  // 가속 장치 실패로 새 세션에 자리를 넘긴 세션 (다른 추론이 아직 쓸 수 있어 분석이 모두 끝날 때 닫음)
  final List<Future<OrtSession>> _retiredSessions = <Future<OrtSession>>[];
  // 고른 실행 장치 (개발자 도구), 다음 히트맵 세션부터 적용
  InferenceAccelerator _selectedAccelerator = InferenceAccelerator.cpu;
  // 가속 장치가 실패해 CPU 로 돌아갔는지 (다시 고르기 전까지 CPU)
  bool _hasFallenBackToCpu = false;

  /// 히트맵 세션이 실제로 쓰는 실행 장치 (고른 장치, 실패 뒤에는 CPU)
  InferenceAccelerator get activeAccelerator =>
      _hasFallenBackToCpu ? InferenceAccelerator.cpu : _selectedAccelerator;

  /// 실행 장치 고르기 (개발자 도구): 지금 분석이 없으면 히트맵 세션을 닫아 다음 추론부터 적용
  Future<void> selectAccelerator(InferenceAccelerator accelerator) async {
    _selectedAccelerator = accelerator;
    _hasFallenBackToCpu = false;
    if (_heatmapUserCount == 0) await _closeHeatmapSessions();
  }

  /// 스레드 수는 지정하지 않음 (ORT 기본 = 기기 코어 수 기준), 바쁜 대기 끔, 히트맵 실행 장치
  @override
  String get threadSettingLabel =>
      'ortIntraOpThreads=default spinning=off processors=${Platform.numberOfProcessors}'
      ' accelerator=${activeAccelerator.label}';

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
    final List<int> shape = <int>[1, 9, height, width];
    final InferenceAccelerator accelerator = activeAccelerator;
    try {
      return await _runSingle(
        await _sessionOf(asset),
        framesInputName,
        frames,
        shape,
        heatmapOutputName,
      );
    } on Object catch (error) {
      if (accelerator == InferenceAccelerator.cpu) rethrow;
      _fallBackToCpu(accelerator, error);
      return _runSingle(
        await _sessionOf(asset),
        framesInputName,
        frames,
        shape,
        heatmapOutputName,
      );
    }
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

  /// 가속 장치 실패 (첫 1회만): CPU 로 바꾸고 히트맵 세션 물리기 > 현장 기록 메모 (다음 세션은 CPU)
  void _fallBackToCpu(InferenceAccelerator failedAccelerator, Object error) {
    if (_hasFallenBackToCpu) return;
    _hasFallenBackToCpu = true;
    for (final String asset in <String>[addressModelAsset, flightModelAsset]) {
      final Future<OrtSession>? pending = _sessions.remove(asset);
      if (pending != null) _retiredSessions.add(pending);
    }
    final String line =
        '$acceleratorNotePrefix${failedAccelerator.label} failed > ${InferenceAccelerator.cpu.label} : $error';
    AppLogger.warning(_logTag, line);
    AnalysisTrace.noted(line);
  }

  /// 히트맵 세션·물린 세션 닫기 (실패한 생성·닫기는 무시, 다음 분석이 다시 만듦)
  Future<void> _closeHeatmapSessions() async {
    final List<Future<OrtSession>> closingSessions = <Future<OrtSession>>[
      ..._retiredSessions,
      for (final String asset in <String>[addressModelAsset, flightModelAsset])
        ?_sessions.remove(asset),
    ];
    _retiredSessions.clear();
    for (final Future<OrtSession> pending in closingSessions) {
      try {
        await (await pending).close();
      } on Object {
        // 만들다 실패한 세션·이미 닫힌 세션은 정리할 것 없음
      }
    }
  }

  /// 처음이면 앱 번들에서 세션 생성 (실패한 세션은 다음 호출에 다시 시도), 히트맵 세션은 지금 실행 장치
  Future<OrtSession> _sessionOf(String asset) {
    final Future<OrtSession> pending = _sessions[asset] ??= _createSession(
      asset,
    );
    return pending.catchError((Object error) {
      _sessions.remove(asset);
      throw error;
    });
  }

  /// 세션 생성: 소리 모델은 CPU, 히트맵 모델은 실행 장치 (가속 장치면 CPU 를 뒤에 붙여 지원 안 되는 연산은 CPU, 현장 기록에 장치 메모)
  Future<OrtSession> _createSession(String asset) {
    final InferenceAccelerator accelerator = asset == soundModelAsset
        ? InferenceAccelerator.cpu
        : activeAccelerator;
    if (asset != soundModelAsset) {
      AnalysisTrace.noted('$acceleratorNotePrefix${accelerator.label}');
    }
    return _onnxRuntime.createSessionFromAsset(
      asset,
      options: OrtSessionOptions(
        sessionConfigs: _sessionConfigs,
        providers: _providersOf(accelerator),
      ),
    );
  }

  /// 실행 장치 > ORT 실행 공급자 목록 (CPU 는 지정하지 않음: 지금까지와 같은 기본 경로)
  static List<OrtProvider>? _providersOf(InferenceAccelerator accelerator) =>
      switch (accelerator) {
        InferenceAccelerator.cpu => null,
        InferenceAccelerator.xnnpack => <OrtProvider>[
          OrtProvider.XNNPACK,
          OrtProvider.CPU,
        ],
        InferenceAccelerator.nnapi => <OrtProvider>[
          OrtProvider.NNAPI,
          OrtProvider.CPU,
        ],
        InferenceAccelerator.coreMl => <OrtProvider>[
          OrtProvider.CORE_ML,
          OrtProvider.CPU,
        ],
      };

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
