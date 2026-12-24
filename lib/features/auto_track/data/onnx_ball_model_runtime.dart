import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../domain/analysis_trace.dart';
import '../domain/ball_model_runtime.dart';
import '../domain/inference_accelerator.dart';
import 'android_native_heatmap_sessions_stub.dart'
    if (dart.library.ffi) 'android_native_heatmap_sessions.dart';
import 'core_ml_heatmap_session.dart';
import 'heatmap_accelerator_selection.dart';
import 'heatmap_session_options.dart';
import 'inference_accelerator_run_marker.dart';
import 'ort_single_output_runner.dart';

/// 앱 번들 ONNX 모델 실행 (flutter_onnxruntime, 추론은 네이티브 백그라운드 스레드)
/// 히트맵 모델은 시드 3개 평균을 한 그래프로 합친 모델 1개 = 세션 1개 (원본: M5 동결 frozen/, 시드 평균 = torch.stack(...).mean(0), #205)
/// 히트맵 세션은 분석 1건 동안 유지, 쓰는 분석이 없으면 닫아 ORT 메모리 영역 반환 (#205). 소리 세션은 작아 앱 수명 동안 유지
/// 히트맵 실행 장치는 첫 실행 측정이 고른 값, 측정 전에는 CPU (#320, #488)
/// 가속 장치 실패·비정상 출력은 CPU 로 바꿔 같은 추론 다시 실행, CPU 실패는 호출자에게 그대로 던짐 (규칙 방식으로 물러남)
/// CoreML: 비행 모델 576 이하 입력만 고정 크기 네이티브 세션, 그 외 입력과 앱이 뒤에 있을 때는 CPU 세션
class OnnxBallModelRuntime implements BallModelRuntime {
  OnnxBallModelRuntime._();

  static final OnnxBallModelRuntime shared = OnnxBallModelRuntime._();

  // 앱 번들 모델 경로 (pubspec assets/models/): 어드레스 v1·비행 fv3 train_all step 2000 시드 0·1·2 평균 그래프
  // 생성: tool/models/merge_heatmap_seed_models.py (원본 F/model_b_heatmap/frozen)
  static const String addressModelAsset =
      'assets/models/address_v1_seed_mean.onnx';
  static const String flightModelAsset =
      'assets/models/flight_fv3_seed_mean.onnx';
  // 비행 모델 높이·너비 576 고정본 (iOS CoreML 전용, tool/models/fix_heatmap_model_size.py)
  // 576 = 비행 추론 상자 최대 한 변 (heatmap_inference_planner.dart 타일 3개 + 여유 560 > 64 단위), 더 큰 입력은 CPU
  static const String fixedFlightModelAsset =
      'assets/models/flight_fv3_seed_mean_576.onnx';
  static const int fixedFlightModelSide = 576;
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
  static const Map<String, String> sessionConfigs = <String, String>{
    'mlas.disable_kleidiai': '1',
    'session.intra_op.allow_spinning': '0',
    'session.inter_op.allow_spinning': '0',
  };

  final OnnxRuntime _onnxRuntime = OnnxRuntime();
  final Map<String, Future<OrtSession>> _sessions =
      <String, Future<OrtSession>>{};
  // 히트맵 세션을 쓰는 중인 분석 수 (0 이 되면 히트맵 세션 닫음)
  int _heatmapUserCount = 0;
  // 가속 장치 실패로 새 세션에 자리를 넘긴 세션 (다른 추론이 아직 쓸 수 있어 분석이 모두 끝날 때 닫음)
  final List<Future<OrtSession>> _retiredSessions = <Future<OrtSession>>[];
  final HeatmapAcceleratorSelection _acceleratorSelection =
      HeatmapAcceleratorSelection();
  AppLifecycleListener? _lifecycleListener;
  // 안드로이드 CPU 추론은 직접 호출 세션, 한 번 실패하면 앱이 끝날 때까지 플러그인 경로 (#675)
  final AndroidNativeHeatmapSessions _nativeSessions =
      AndroidNativeHeatmapSessions(
        inputName: framesInputName,
        outputName: heatmapOutputName,
        sessionConfigs: sessionConfigs,
      );
  bool _canUseNativeSessions = Platform.isAndroid;
  // CoreML 고정 크기 비행 세션 (CoreML 로 처음 추론할 때 만듦, 히트맵 세션과 함께 닫음)
  CoreMlHeatmapSession? _coreMlFlightSession;

  /// 히트맵 세션이 실제로 쓰는 실행 장치 (고른 장치, 실패 뒤에는 CPU)
  InferenceAccelerator get activeAccelerator =>
      _acceleratorSelection.activeAccelerator;

  @override
  String get acceleratorLabel => activeAccelerator.label;

  /// 히트맵 분석이 돌고 있는지 (첫 실행 측정은 분석과 겹치지 않음)
  bool get isAnalyzing => _heatmapUserCount > 0;

  /// 첫 실행 측정이 고른 가속 장치 적용: 표식 연결 > 앱 앞뒤 전환 구독 (구독은 1회, 앱 수명 동안 유지)
  void applyChosenAccelerator(
    InferenceAccelerator accelerator,
    InferenceAcceleratorRunMarker marker,
  ) {
    _acceleratorSelection.applyChosenAccelerator(
      recommended: accelerator,
      marker: marker,
    );
    _lifecycleListener ??= AppLifecycleListener(
      onStateChange: (AppLifecycleState state) => unawaited(
        _acceleratorSelection.handleForegroundChanged(
          isForeground: state == AppLifecycleState.resumed,
        ),
      ),
    );
  }

  /// 실행 장치 고르기 (개발자 도구): 지금 분석이 없으면 히트맵 세션을 닫아 다음 추론부터 적용
  Future<void> selectAccelerator(InferenceAccelerator accelerator) async {
    await _acceleratorSelection.select(accelerator);
    if (_heatmapUserCount == 0) await _closeHeatmapSessions();
  }

  /// 스레드 수: CPU 는 지정하지 않음 (ORT 기본 = 기기 코어 수 기준), XNNPACK 은 코어 수, 바쁜 대기 끔, 히트맵 실행 장치
  @override
  String get threadSettingLabel =>
      'ortIntraOpThreads=${HeatmapSessionOptions.intraOpThreadsOf(activeAccelerator) ?? 'default'} spinning=off processors=${Platform.numberOfProcessors}'
      ' accelerator=${activeAccelerator.label}';

  // 진행 중 추론 수 (0 일 때만 세션을 닫음)
  int _runningPredictionCount = 0;

  @override
  Future<void> releaseIdleSessions() async {
    if (_runningPredictionCount == 0) await _closeHeatmapSessions();
  }

  @override
  Future<Float32List> predictHeatmap(
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  }) async {
    _runningPredictionCount++;
    try {
      return await _predictHeatmap(kind, frames, height: height, width: width);
    } finally {
      _runningPredictionCount--;
    }
  }

  Future<Float32List> _predictHeatmap(
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  }) async {
    final InferenceAccelerator accelerator =
        _acceleratorSelection.runnableAccelerator;
    if (accelerator == InferenceAccelerator.cpu) {
      return _predictOnSession(kind, frames, height: height, width: width);
    }
    final int departureCountAtStart =
        _acceleratorSelection.backgroundDepartureCount;
    try {
      final Float32List heatmap = await _predictAccelerated(
        accelerator,
        kind,
        frames,
        height: height,
        width: width,
      );
      if (!_hasOnlyFiniteValues(heatmap)) {
        throw StateError('non-finite heatmap');
      }
      return heatmap;
    } on Object catch (error) {
      if (_acceleratorSelection.tryExcuseBackgroundFailure(
        accelerator,
        error,
        departureCountAtStart: departureCountAtStart,
      )) {
        // 중단된 네이티브 세션은 버림 (앞 화면에서 새로 만듦)
        unawaited(_closeCoreMlSession());
      } else {
        _fallBackToCpu(accelerator, error);
      }
      return _predictOnSession(kind, frames, height: height, width: width);
    }
  }

  /// 가속 장치 추론: CoreML 은 고정 크기 안 비행 입력만 네이티브 세션, 나머지는 지금 장치의 히트맵 세션
  Future<Float32List> _predictAccelerated(
    InferenceAccelerator accelerator,
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  }) {
    if (accelerator == InferenceAccelerator.coreMl &&
        kind == BallHeatmapModelKind.flight) {
      final CoreMlHeatmapSession coreMlSession = _coreMlFlightSession ??=
          CoreMlHeatmapSession(
            modelAsset: fixedFlightModelAsset,
            side: fixedFlightModelSide,
          );
      if (coreMlSession.canPredict(height: height, width: width)) {
        return coreMlSession.predict(frames, height: height, width: width);
      }
    }
    return _predictOnSession(kind, frames, height: height, width: width);
  }

  /// 히트맵 세션 (지금 실행 장치) 추론: 안드로이드 CPU 는 직접 호출, 그 외와 직접 호출 실패는 플러그인
  Future<Float32List> _predictOnSession(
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
    while (_canUseNativeSessions &&
        activeAccelerator == InferenceAccelerator.cpu) {
      try {
        return await _nativeSessions.predict(asset, frames, shape);
      } on NativeSessionsClosedException {
        // 정상 닫힘과 겹침: 새 세션으로 다시 (다른 추론의 실패로 닫힌 경우는 위 조건에서 플러그인으로)
      } on Object catch (error) {
        _canUseNativeSessions = false;
        AnalysisTrace.noted('native-ort-failed $error');
        await _nativeSessions.close();
      }
    }
    return OrtSingleOutputRunner.run(
      await _sessionOf(asset),
      framesInputName,
      frames,
      shape,
      heatmapOutputName,
    );
  }

  /// 가속 장치 출력 확인: NaN·무한대가 하나라도 있으면 false
  static bool _hasOnlyFiniteValues(Float32List heatmap) {
    for (final double probability in heatmap) {
      if (!probability.isFinite) return false;
    }
    return true;
  }

  @override
  Future<double> scoreImpactSound(Float32List logMel) async {
    final OrtSession session = await _sessionOf(soundModelAsset);
    final Float32List score = await OrtSingleOutputRunner.run(
      session,
      logMelInputName,
      logMel,
      logMelShape,
      scoreOutputName,
    );
    return score.first;
  }

  /// 분석 1건 동안 히트맵 세션 유지 > 끝나면(성공·실패·취소 공통) 다른 분석이 안 쓰면 닫음
  /// 첫 분석 시작에 가속 분석 표식, 마지막 분석 끝에 지움 (앱이 분석 중 꺼지면 다음 실행은 CPU)
  @override
  Future<T> useHeatmapSessions<T>(Future<T> Function() analysis) async {
    _heatmapUserCount++;
    try {
      if (_heatmapUserCount == 1) await _acceleratorSelection.beginAnalysis();
      return await analysis();
    } finally {
      _heatmapUserCount--;
      if (_heatmapUserCount == 0) {
        await _closeHeatmapSessions();
        await _acceleratorSelection.endAnalysis();
      }
    }
  }

  /// 가속 장치 실패 (첫 1회만): CPU 로 바꾸고 히트맵 세션 물리기 (다음 세션은 CPU, CoreML 세션은 분석 끝에 닫음)
  void _fallBackToCpu(InferenceAccelerator failedAccelerator, Object error) {
    final bool didFallBack = _acceleratorSelection.tryFallBackToCpu(
      failedAccelerator,
      error,
    );
    if (!didFallBack) return;
    for (final String asset in <String>[addressModelAsset, flightModelAsset]) {
      final Future<OrtSession>? pending = _sessions.remove(asset);
      if (pending != null) _retiredSessions.add(pending);
    }
  }

  /// 히트맵 세션·물린 세션·CoreML 세션 닫기 (실패한 생성·닫기는 무시, 다음 분석이 다시 만듦)
  Future<void> _closeHeatmapSessions() async {
    await _closeCoreMlSession();
    await _nativeSessions.close();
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

  Future<void> _closeCoreMlSession() async {
    final CoreMlHeatmapSession? coreMlSession = _coreMlFlightSession;
    _coreMlFlightSession = null;
    await coreMlSession?.close();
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
      AnalysisTrace.noted(
        '${HeatmapAcceleratorSelection.acceleratorNotePrefix}${accelerator.label}',
      );
    }
    return _onnxRuntime.createSessionFromAsset(
      asset,
      options: OrtSessionOptions(
        intraOpNumThreads: HeatmapSessionOptions.intraOpThreadsOf(accelerator),
        sessionConfigs: sessionConfigs,
        providers: HeatmapSessionOptions.providersOf(accelerator),
      ),
    );
  }
}
