import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/device_optimization_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/device_optimization_probe.dart';
import 'package:ballpen_shot/features/auto_track/data/inference_accelerator_run_marker.dart';
import 'package:ballpen_shot/features/auto_track/domain/device_optimization_decision.dart';
import 'package:ballpen_shot/features/auto_track/domain/inference_accelerator.dart';
import '../../support/table_test_runner.dart';

const InferenceAccelerator _cpu = InferenceAccelerator.cpu;
const InferenceAccelerator _coreMl = InferenceAccelerator.coreMl;

AcceleratorMeasurement _measurement(int microseconds, double probability) => (
  totalMicroseconds: microseconds,
  heatmaps: <Float32List>[
    Float32List.fromList(<double>[probability]),
  ],
);

InferenceAccelerator _choose(int microseconds, double probability) =>
    DeviceOptimizationDecision.choose(
      cpu: _measurement(1000, 0.5),
      candidates: <InferenceAccelerator, AcceleratorMeasurement>{
        _coreMl: _measurement(microseconds, probability),
      },
    );

/// CoreML 은 바로, CPU 는 30ms 뒤에 답하는 실행기 (isFailing: CoreML 추론 실패)
class _FakeProbe implements DeviceOptimizationProbe {
  _FakeProbe({this.isFailing = false});

  final bool isFailing;
  InferenceAccelerator? appliedAccelerator;

  @override
  List<InferenceAccelerator> get candidates => <InferenceAccelerator>[_coreMl];
  @override
  int get inputCount => 2;
  @override
  bool get isAnalyzing => false;

  @override
  Future<Float32List> run(InferenceAccelerator accelerator, int input) async {
    if (accelerator == _cpu) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    } else if (isFailing) {
      throw StateError('core ml failed');
    }
    return Float32List.fromList(<double>[0.5]);
  }

  @override
  Future<void> close(InferenceAccelerator accelerator) async {}
  @override
  Future<void> apply(InferenceAccelerator accelerator) async =>
      appliedAccelerator = accelerator;
}

/// 앱 실행 1회 > 상태 변화 기록과 고른 장치 (저장소는 실행 사이에 유지)
Future<(List<DeviceOptimizationStatus>, InferenceAccelerator?)> _launch(
  AppPreferenceStore store,
  _FakeProbe probe, {
  AppPreferenceStore? markerStore,
  PreviousProcessExitReason exitReason = PreviousProcessExitReason.unknown,
  String version = '1|iOS 1',
  DateTime Function() clock = DateTime.now,
}) async {
  final ProviderContainer container = ProviderContainer(
    overrides: [
      appPreferenceStoreProvider.overrideWithValue(store),
      deviceOptimizationProbeProvider.overrideWithValue(probe),
      previousProcessExitProvider.overrideWith(
        (Ref ref) => PreviousProcessExit(reason: exitReason),
      ),
      deviceOptimizationVersionProvider.overrideWith((Ref ref) => version),
      deviceOptimizationClockProvider.overrideWithValue(clock),
      inferenceRunMarkerProvider.overrideWithValue(
        InferenceAcceleratorRunMarker(
          markerStore ?? MemoryAppPreferenceStore(),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  final List<DeviceOptimizationStatus> statuses = <DeviceOptimizationStatus>[];
  container.listen(deviceOptimizationProvider, (_, state) {
    if (statuses.isEmpty || statuses.last != state.status) {
      statuses.add(state.status);
    }
  });
  await container.read(deviceOptimizationProvider.notifier).start();
  return (statuses, probe.appliedAccelerator);
}

/// 저장된 선택(CoreML)에서 시작해 첫 실행은 끊김 흔적이 있음 > 이어지는 실행마다 적용한 장치
/// steps: cut 끊김 흔적 남기고 실행, finish 가속 분석이 끝까지 돈 뒤, try 그냥 실행
Future<List<InferenceAccelerator?>> _appliedAfterRuns(
  String steps, {
  PreviousProcessExitReason exitReason = PreviousProcessExitReason.unknown,
}) async {
  final AppPreferenceStore store = MemoryAppPreferenceStore();
  final AppPreferenceStore markerStore = MemoryAppPreferenceStore();
  final InferenceAcceleratorRunMarker marker = InferenceAcceleratorRunMarker(
    markerStore,
  );
  Future<InferenceAccelerator?> run() async =>
      (await _launch(
        store,
        _FakeProbe(),
        markerStore: markerStore,
        exitReason: exitReason,
      )).$2;
  await run();
  await marker.markRunning('CoreML');
  final List<InferenceAccelerator?> applied = <InferenceAccelerator?>[
    await run(),
  ];
  for (final String step in steps.split(' ')) {
    if (step == 'finish') {
      await marker.resetInterruptions();
      continue;
    }
    if (step == 'cut') await marker.markRunning('CoreML');
    applied.add(await run());
  }
  return applied;
}

/// 7일 재시도 (#523): _appliedAfterRuns 에 시계·버전 단계 추가
/// steps: +Nd / -Nd 시계 이동, app2 앱 업데이트, os2 OS 업데이트 (나머지는 _appliedAfterRuns 와 같음)
Future<List<InferenceAccelerator?>> _appliedAfterRetryRuns(
  String steps, {
  PreviousProcessExitReason exitReason = PreviousProcessExitReason.unknown,
}) async {
  final AppPreferenceStore store = MemoryAppPreferenceStore();
  final AppPreferenceStore markerStore = MemoryAppPreferenceStore();
  final InferenceAcceleratorRunMarker marker = InferenceAcceleratorRunMarker(
    markerStore,
  );
  DateTime now = DateTime(2026, 12, 1);
  String appVersion = '1';
  String osVersion = 'iOS 1';
  Future<InferenceAccelerator?> run() async =>
      (await _launch(
        store,
        _FakeProbe(),
        markerStore: markerStore,
        exitReason: exitReason,
        version: '$appVersion|$osVersion',
        clock: () => now,
      )).$2;
  await run();
  await marker.markRunning('CoreML');
  final List<InferenceAccelerator?> applied = <InferenceAccelerator?>[
    await run(),
  ];
  for (final String step in steps.split(' ')) {
    final RegExpMatch? clockStep = RegExp(r'^([+-])(\d+)d$').firstMatch(step);
    if (clockStep != null) {
      final Duration shift = Duration(days: int.parse(clockStep.group(2)!));
      now = clockStep.group(1) == '+' ? now.add(shift) : now.subtract(shift);
      continue;
    }
    switch (step) {
      case 'finish':
        await marker.resetInterruptions();
      case 'app2':
        appVersion = '2';
      case 'os2':
        osVersion = 'iOS 2';
      case 'cut':
        await marker.markRunning('CoreML');
        applied.add(await run());
      default:
        applied.add(await run());
    }
  }
  return applied;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testRows('첫 실행 측정: 판정, 저장 복원, 실패·중단은 CPU', <String, Future<void> Function()>{
    '15% 이상 빠르고 출력이 같을 때만 가속': () async {
      expect(_choose(850, 0.505), _coreMl);
      expect(_choose(860, 0.5), _cpu);
      expect(_choose(500, 0.53), _cpu);
      expect(_choose(500, double.nan), _cpu);
    },
    '측정은 진행 중을 거쳐 끝, 다음 실행은 바로 끝': () async {
      final AppPreferenceStore store = MemoryAppPreferenceStore();
      // CPU 때 잰 예상 시간 기록은 가속 장치를 고르면 비움
      await store.writeString('analysisSpeedRecords', '{"a": [3.0]}');
      expect(
        await _launch(store, _FakeProbe()).then((result) => result.$1),
        <DeviceOptimizationStatus>[
          DeviceOptimizationStatus.running,
          DeviceOptimizationStatus.done,
        ],
      );
      final (statuses, applied) = await _launch(store, _FakeProbe());
      expect(statuses, <DeviceOptimizationStatus>[
        DeviceOptimizationStatus.done,
      ]);
      expect(applied, _coreMl);
      expect(await store.readString('analysisSpeedRecords'), '{}');
    },
    '가속 추론 실패는 CPU 로 끝': () async {
      final (statuses, applied) = await _launch(
        MemoryAppPreferenceStore(),
        _FakeProbe(isFailing: true),
      );
      expect(statuses.last, DeviceOptimizationStatus.done);
      expect(applied, isNull);
    },
    '한 번 끊기면 그 실행만 CPU, 다음 실행에 다시 시도': () async {
      expect(await _appliedAfterRuns('try'), <InferenceAccelerator?>[
        null,
        _coreMl,
      ]);
    },
    '연달아 두 번 끊기면 CPU 유지': () async {
      expect(await _appliedAfterRuns('cut try'), <InferenceAccelerator?>[
        null,
        null,
        _cpu,
      ]);
    },
    '종료 사유별: 크래시·알 수 없음만 끊김으로 셈': () async {
      for (final PreviousProcessExitReason reason
          in PreviousProcessExitReason.values) {
        final bool isCounted =
            reason == PreviousProcessExitReason.crash ||
            reason == PreviousProcessExitReason.unknown;
        expect(
          await _appliedAfterRuns('cut try', exitReason: reason),
          isCounted
              ? <InferenceAccelerator?>[null, null, _cpu]
              : <InferenceAccelerator?>[_coreMl, _coreMl, _coreMl],
          reason: reason.name,
        );
      }
    },
    '사유 모를 끊김으로 CPU: 7일 전에는 CPU 유지': () async {
      expect(
        await _appliedAfterRetryRuns('cut +6d try'),
        <InferenceAccelerator?>[null, null, _cpu],
      );
    },
    '7일 뒤 1회 재시도, 끝까지 돌면 끊김 횟수와 재시도 상태 초기화': () async {
      expect(
        await _appliedAfterRetryRuns('cut +8d try finish cut try'),
        <InferenceAccelerator?>[null, null, _coreMl, null, _coreMl],
      );
    },
    '재시도 중 끊기면 앱 업데이트까지 CPU (OS 업데이트 뒤에도)': () async {
      expect(
        await _appliedAfterRetryRuns('cut +8d try cut +30d try os2 try'),
        <InferenceAccelerator?>[null, null, _coreMl, null, _cpu, _cpu],
      );
    },
    '앱 버전이 바뀌면 다시 측정': () async {
      expect(
        await _appliedAfterRetryRuns('cut +8d try cut app2 try'),
        <InferenceAccelerator?>[null, null, _coreMl, null, _coreMl],
      );
    },
    '시계를 되돌리면 그때부터 다시 7일': () async {
      expect(
        await _appliedAfterRetryRuns('cut -30d try +6d try +2d try'),
        <InferenceAccelerator?>[null, null, _cpu, _cpu, _coreMl],
      );
    },
    '크래시로 정한 CPU 는 재시도 없음': () async {
      expect(
        await _appliedAfterRetryRuns(
          'cut +8d try',
          exitReason: PreviousProcessExitReason.crash,
        ),
        <InferenceAccelerator?>[null, null, _cpu],
      );
    },
    '사이에 가속 분석이 끝나면 다시 첫 번째로 셈': () async {
      expect(await _appliedAfterRuns('finish cut try'), <InferenceAccelerator?>[
        null,
        null,
        _coreMl,
      ]);
    },
    '가속 분석 중 꺼진 흔적이 있으면 재지 않고 CPU': () async {
      final AppPreferenceStore markerStore = MemoryAppPreferenceStore();
      await InferenceAcceleratorRunMarker(markerStore).markRunning('CoreML');
      final (statuses, applied) = await _launch(
        MemoryAppPreferenceStore(),
        _FakeProbe(),
        markerStore: markerStore,
      );
      expect(statuses, <DeviceOptimizationStatus>[
        DeviceOptimizationStatus.done,
      ]);
      expect(applied, isNull);
    },
  });
}
