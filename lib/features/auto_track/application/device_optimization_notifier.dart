import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/device_optimization_probe.dart';
import 'package:ballpen_shot/features/auto_track/application/device_optimization_state.dart';
import 'package:ballpen_shot/features/auto_track/data/inference_accelerator_run_marker.dart';
import 'package:ballpen_shot/features/auto_track/data/onnx_device_optimization_probe.dart';
import 'package:ballpen_shot/features/auto_track/domain/device_optimization_decision.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_output_comparison.dart';
import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';

export 'package:ballpen_shot/features/auto_track/application/device_optimization_state.dart';

final deviceOptimizationProbeProvider = Provider<DeviceOptimizationProbe>(
  (Ref ref) => OnnxDeviceOptimizationProbe(),
);

/// 비교할 가속 장치가 있는지 (false 면 화면은 최적화 안내·설정 줄을 보이지 않음)
final hasDeviceOptimizationCandidateProvider = Provider<bool>(
  (Ref ref) => ref.watch(deviceOptimizationProbeProvider).candidates.isNotEmpty,
);

final inferenceRunMarkerProvider = Provider<InferenceAcceleratorRunMarker>(
  (Ref ref) => InferenceAcceleratorRunMarker.inApplicationSupport(),
);

/// 저장한 선택의 유효 범위: 앱 버전 + OS 버전 (바뀌면 다시 측정)
final deviceOptimizationVersionProvider = FutureProvider<String>((
  Ref ref,
) async {
  final PackageInfo packageInfo = await PackageInfo.fromPlatform();
  return '${packageInfo.version}+${packageInfo.buildNumber}|${Platform.operatingSystemVersion}';
});

/// 지금 시각 (재시도 대기 7일 판정, 시험에서 교체)
final deviceOptimizationClockProvider = Provider<DateTime Function()>(
  (Ref ref) => DateTime.now,
);

final deviceOptimizationProvider =
    NotifierProvider<DeviceOptimizationNotifier, DeviceOptimizationState>(
      DeviceOptimizationNotifier.new,
    );

/// 휴대폰 맞춤 측정 (#488): 저장값 복원(시작 전 > 끝) 또는 측정(시작 전 > 진행 중 > 끝), 측정 전·실패·의심은 CPU
/// 멈춤 3가지: pause(), 앱이 뒤로 감(돌아오면 이어서), 분석 시작. 이어서 시작하면 끝낸 장치는 다시 재지 않음
class DeviceOptimizationNotifier extends Notifier<DeviceOptimizationState> {
  // preferences.json: {"version": "...", "accelerator": "coreMl"}
  static const String choicePreferenceKey = 'deviceOptimizationChoice';
  // preferences.json: 가속 장치를 재는 동안 버전 문자열, 남아 있으면 측정 중 앱이 꺼진 것
  static const String measuringPreferenceKey = 'deviceOptimizationMeasuring';
  static const String _logTag = 'device optimization';
  // 진행 단계 = 장치마다 준비 추론 1 + 입력 수
  static const int _warmUpStepCount = 1;
  // 가속 중 연달아 이만큼 끊기면 이 버전은 CPU 로 확정
  static const int maximumInterruptionCount = 2;
  // 사유를 모르는 끊김으로 CPU 가 된 뒤 가속을 1회 다시 시도하기까지 (#523)
  static const Duration acceleratorRetryDelay = Duration(days: 7);

  Future<void> _restored = Future<void>.value();
  Future<void>? _measurement;
  bool _isPauseRequested = false;
  bool _isPausedByBackground = false;
  final Map<InferenceAccelerator, AcceleratorMeasurement> _measurements =
      <InferenceAccelerator, AcceleratorMeasurement>{};

  @override
  DeviceOptimizationState build() {
    final AppLifecycleListener listener = AppLifecycleListener(
      onHide: _pauseForBackground,
      onResume: _resumeFromBackground,
    );
    ref.onDispose(listener.dispose);
    _restored = _restore();
    return const DeviceOptimizationState();
  }

  /// 시작 (멈춤이면 이어서), 진행 중·끝이면 그대로
  Future<void> start() async {
    await _restored;
    if (!ref.mounted || state.status == DeviceOptimizationStatus.done) return;
    _isPauseRequested = false;
    await (_measurement ??= _measure().whenComplete(() => _measurement = null));
  }

  /// 진행 중 > 멈춤 (지금 추론 1회가 끝나면 멈춤)
  void pause() {
    if (state.status != DeviceOptimizationStatus.running) return;
    _isPauseRequested = true;
    _publish(DeviceOptimizationStatus.stopped);
  }

  /// 저장한 선택을 지우고 처음부터
  Future<void> runAgain() async {
    await _restored;
    await _measurement;
    if (!ref.mounted) return;
    await _store.writeString(choicePreferenceKey, '');
    await ref.read(inferenceRunMarkerProvider).resetInterruptions();
    await ref
        .read(deviceOptimizationProbeProvider)
        .apply(InferenceAccelerator.cpu);
    _measurements.clear();
    state = const DeviceOptimizationState();
    await start();
  }

  AppPreferenceStore get _store => ref.read(appPreferenceStoreProvider);

  void _pauseForBackground() {
    if (state.status != DeviceOptimizationStatus.running) return;
    _isPausedByBackground = true;
    pause();
  }

  void _resumeFromBackground() {
    if (!_isPausedByBackground) return;
    _isPausedByBackground = false;
    unawaited(_resumeAfterStop());
  }

  Future<void> _resumeAfterStop() async {
    await _measurement;
    if (ref.mounted) await start();
  }

  /// 저장값 복원: 가속 중 꺼진 흔적이 장치 탓일 수 있으면 세어 CPU (2회 연속이면 확정), 아니면 같은 버전의 선택 적용
  Future<void> _restore() async {
    try {
      final String version = await ref.read(
        deviceOptimizationVersionProvider.future,
      );
      final InferenceAcceleratorRunMarker marker = ref.read(
        inferenceRunMarkerProvider,
      );
      final bool hasInterruption =
          await marker.readInterruptedAccelerator() != null ||
          await _store.readString(measuringPreferenceKey) == version;
      if (hasInterruption) {
        final PreviousProcessExit exit = await ref.read(
          previousProcessExitProvider.future,
        );
        await marker.clear();
        await _store.writeString(measuringPreferenceKey, '');
        if (exit.canBeAcceleratorFault) {
          final int interruptionCount = await marker.recordInterruption(
            version,
          );
          final bool isRetryInterrupted = await _blockInterruptedRetry(version);
          // 처음 끊김: 이번 실행만 CPU, 저장한 선택은 두어 다음 실행에 한 번 더 시도
          if (!isRetryInterrupted &&
              interruptionCount < maximumInterruptionCount) {
            if (ref.mounted) _publish(DeviceOptimizationStatus.done);
            return;
          }
          if (!isRetryInterrupted &&
              exit.reason == PreviousProcessExitReason.unknown) {
            await _scheduleRetry(version);
          }
          await _finish(version, InferenceAccelerator.cpu);
          return;
        }
        // 메모리 부족·사용자 종료 등은 장치 탓이 아님: 세지 않고 저장한 선택 그대로
        AppLogger.info(
          _logTag,
          'interruption not counted : reason=${exit.reason.name}',
        );
      }
      await _applyRetryState(version);
      final InferenceAccelerator? stored = await _readChoice(version);
      if (stored == null || !ref.mounted) return;
      await ref.read(deviceOptimizationProbeProvider).apply(stored);
      _publish(DeviceOptimizationStatus.done);
    } on Object catch (error) {
      AppLogger.warning(_logTag, 'restore failed > CPU', error: error);
    }
  }

  /// CPU 로 바꾸기 전: 가속 장치를 고른 상태면 7일 뒤 1회 재시도를 예약
  Future<void> _scheduleRetry(String version) async {
    final InferenceAccelerator? interrupted = await _readChoice(version);
    if (interrupted == null || interrupted == InferenceAccelerator.cpu) return;
    await ref.read(inferenceRunMarkerProvider).writeRetry((
      phase: AcceleratorRetryPhase.waiting,
      appVersion: _appVersionOf(version),
      accelerator: interrupted.name,
      decidedAt: ref.read(deviceOptimizationClockProvider)(),
    ));
  }

  /// 재시도 중 다시 끊김 > 앱 업데이트까지 CPU (끊긴 것이 재시도면 true)
  Future<bool> _blockInterruptedRetry(String version) async {
    final InferenceAcceleratorRunMarker marker = ref.read(
      inferenceRunMarkerProvider,
    );
    final AcceleratorRetry? retry = await marker.readRetry();
    if (retry == null ||
        retry.phase != AcceleratorRetryPhase.trying ||
        retry.appVersion != _appVersionOf(version)) {
      return false;
    }
    await marker.writeRetry(_withPhase(retry, AcceleratorRetryPhase.blocked));
    return true;
  }

  /// 같은 앱 버전의 재시도 상태: blocked 는 OS 업데이트 뒤에도 CPU, waiting 은 7일 지나면 가속 선택을 되살림
  Future<void> _applyRetryState(String version) async {
    final InferenceAcceleratorRunMarker marker = ref.read(
      inferenceRunMarkerProvider,
    );
    final AcceleratorRetry? retry = await marker.readRetry();
    if (retry == null || retry.appVersion != _appVersionOf(version)) return;
    if (retry.phase == AcceleratorRetryPhase.blocked) {
      await _finish(version, InferenceAccelerator.cpu);
      return;
    }
    if (retry.phase != AcceleratorRetryPhase.waiting) return;
    final DateTime now = ref.read(deviceOptimizationClockProvider)();
    // 시계를 뒤로 돌림: 지금부터 다시 7일 (미래 시각에 묶이지 않게)
    if (now.isBefore(retry.decidedAt)) {
      await marker.writeRetry((
        phase: retry.phase,
        appVersion: retry.appVersion,
        accelerator: retry.accelerator,
        decidedAt: now,
      ));
      return;
    }
    if (now.difference(retry.decidedAt) < acceleratorRetryDelay) return;
    final InferenceAccelerator? accelerator = InferenceAccelerator.values
        .asNameMap()[retry.accelerator];
    if (accelerator == null) return;
    await marker.writeRetry(_withPhase(retry, AcceleratorRetryPhase.trying));
    await _finish(version, accelerator);
  }

  static AcceleratorRetry _withPhase(
    AcceleratorRetry retry,
    AcceleratorRetryPhase phase,
  ) => (
    phase: phase,
    appVersion: retry.appVersion,
    accelerator: retry.accelerator,
    decidedAt: retry.decidedAt,
  );

  /// '{앱 버전+빌드}|{OS}' > 앱 버전+빌드
  static String _appVersionOf(String version) => version.split('|').first;

  Future<InferenceAccelerator?> _readChoice(String version) async {
    final String? savedJson = await _store.readString(choicePreferenceKey);
    if (savedJson == null || savedJson.isEmpty) return null;
    final Object? saved = jsonDecode(savedJson);
    if (saved is! Map || saved['version'] != version) return null;
    return InferenceAccelerator.values.asNameMap()[saved['accelerator']];
  }

  /// CPU > 후보 장치 순서로 재고 고름, 실패는 CPU
  Future<void> _measure() async {
    final DeviceOptimizationProbe probe = ref.read(
      deviceOptimizationProbeProvider,
    );
    final Stopwatch watch = Stopwatch()..start();
    try {
      final String version = await ref.read(
        deviceOptimizationVersionProvider.future,
      );
      // 후보가 없으면 잴 것이 없어 바로 끝
      if (probe.candidates.isEmpty) {
        await _finish(version, InferenceAccelerator.cpu);
        return;
      }
      for (final InferenceAccelerator accelerator in <InferenceAccelerator>[
        InferenceAccelerator.cpu,
        ...probe.candidates,
      ]) {
        if (_measurements.containsKey(accelerator)) continue;
        if (!await _measureOne(probe, accelerator, version)) return;
      }
      final InferenceAccelerator chosen = DeviceOptimizationDecision.choose(
        cpu: _measurements[InferenceAccelerator.cpu]!,
        candidates: <InferenceAccelerator, AcceleratorMeasurement>{
          for (final InferenceAccelerator candidate in probe.candidates)
            candidate: _measurements[candidate]!,
        },
      );
      AppLogger.info(
        _logTag,
        'measured : ${<String>[for (final MapEntry<InferenceAccelerator, AcceleratorMeasurement> entry in _measurements.entries) '${entry.key.label}=${entry.value.totalMicroseconds ~/ 1000}ms'].join(' ')} > ${chosen.label} in ${watch.elapsedMilliseconds}ms',
      );
      for (final InferenceAccelerator candidate in probe.candidates) {
        AppLogger.info(
          _logTag,
          '${candidate.label} output vs CPU : ${DeviceOptimizationDecision.compareOutputs(_measurements[InferenceAccelerator.cpu]!.heatmaps, _measurements[candidate]!.heatmaps).map((HeatmapComparison comparison) => '${comparison.isSame ? 'same' : 'DIFFERENT'} peaks=${comparison.peakCount} position=${comparison.worstPositionPixels.toStringAsFixed(2)}px confidence=${comparison.worstConfidenceDifference.toStringAsFixed(4)} raw=${comparison.worstRawDifference.toStringAsFixed(4)}').join(' | ')}',
        );
      }
      await probe.apply(chosen);
      await _finish(version, chosen);
    } on Object catch (error) {
      AppLogger.warning(_logTag, 'measure failed > CPU', error: error);
      if (!ref.mounted) return;
      final String version = await ref.read(
        deviceOptimizationVersionProvider.future,
      );
      await _finish(version, InferenceAccelerator.cpu);
    } finally {
      for (final InferenceAccelerator accelerator in <InferenceAccelerator>[
        InferenceAccelerator.cpu,
        ...probe.candidates,
      ]) {
        await probe.close(accelerator);
      }
    }
  }

  /// 장치 하나 재기: 준비 추론(시간 제외, 로그) > 입력마다 시간 합, 멈춤 요청·분석 시작이면 false
  Future<bool> _measureOne(
    DeviceOptimizationProbe probe,
    InferenceAccelerator accelerator,
    String version,
  ) async {
    final bool isAccelerated = accelerator != InferenceAccelerator.cpu;
    final int stepsPerDevice = _warmUpStepCount + probe.inputCount;
    final int finishedSteps = _measurements.length * stepsPerDevice;
    final int totalSteps = (probe.candidates.length + 1) * stepsPerDevice;
    if (isAccelerated) {
      await _store.writeString(measuringPreferenceKey, version);
    }
    try {
      final Stopwatch warmUp = Stopwatch()..start();
      final List<Float32List> heatmaps = <Float32List>[];
      int totalMicroseconds = 0;
      for (int step = 0; step < stepsPerDevice; step++) {
        if (_isPauseRequested || probe.isAnalyzing || !ref.mounted) {
          if (ref.mounted) _publish(DeviceOptimizationStatus.stopped);
          return false;
        }
        state = DeviceOptimizationState(
          status: DeviceOptimizationStatus.running,
          completedStepCount: finishedSteps + step,
          totalStepCount: totalSteps,
        );
        if (step < _warmUpStepCount) {
          await probe.run(accelerator, 0);
          AppLogger.info(
            _logTag,
            '${accelerator.label} ready in ${warmUp.elapsedMilliseconds}ms',
          );
          continue;
        }
        final Stopwatch inference = Stopwatch()..start();
        heatmaps.add(await probe.run(accelerator, step - _warmUpStepCount));
        totalMicroseconds += inference.elapsedMicroseconds;
        AppLogger.info(
          _logTag,
          '${accelerator.label} input ${step - _warmUpStepCount} : ${inference.elapsedMilliseconds}ms',
        );
      }
      _measurements[accelerator] = (
        totalMicroseconds: totalMicroseconds,
        heatmaps: heatmaps,
      );
      return true;
    } finally {
      await probe.close(accelerator);
      if (isAccelerated) {
        await _store.writeString(measuringPreferenceKey, '');
      }
    }
  }

  Future<void> _finish(String version, InferenceAccelerator chosen) async {
    // 장치가 바뀌면 예상 시간 기록을 비움 (저장한 선택이 없으면 CPU 로 잰 기록)
    final String previousChoice =
        await _store.readString(choicePreferenceKey) ?? '';
    final bool isPreviousAccelerated =
        previousChoice.isNotEmpty &&
        !previousChoice.contains('"${InferenceAccelerator.cpu.name}"');
    if (isPreviousAccelerated != (chosen != InferenceAccelerator.cpu) &&
        ref.mounted) {
      await ref.read(analysisSpeedRecordProvider.notifier).clear();
    }
    await _store.writeString(
      choicePreferenceKey,
      jsonEncode(<String, String>{
        'version': version,
        'accelerator': chosen.name,
      }),
    );
    if (ref.mounted) _publish(DeviceOptimizationStatus.done);
  }

  /// 단계 수는 두고 상태만 바꿈 (끝은 전부 채움)
  void _publish(DeviceOptimizationStatus status) {
    state = DeviceOptimizationState(
      status: status,
      completedStepCount: status == DeviceOptimizationStatus.done
          ? state.totalStepCount
          : state.completedStepCount,
      totalStepCount: state.totalStepCount,
    );
  }
}
