import 'dart:async';

import 'package:ballpen_shot/features/auto_track/application/analysis_device_trace.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/domain/device_memory_budget.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier_table.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'synthetic_swing_source.dart';

/// 시험용 메모리 읽기: 정해 둔 예산(MB, null 이면 못 읽음), 경고는 시험이 직접 보냄
class _FakeMemoryBudgetReader implements MemoryBudgetReader {
  _FakeMemoryBudgetReader(this.budgetMegabytes);

  int? budgetMegabytes;
  int? thermalState;
  void Function(String source)? _onMemoryWarning;

  @override
  Future<DeviceMemoryBudget?> readMemoryBudget() async {
    final int? budget = budgetMegabytes;
    if (budget == null) return null;
    return DeviceMemoryBudget(
      platformName: DeviceMemoryBudget.iosPlatformName,
      availableMegabytes: budget,
      thermalState: thermalState,
    );
  }

  @override
  void listenMemoryWarnings(void Function(String source) onMemoryWarning) =>
      _onMemoryWarning = onMemoryWarning;

  void sendWarning(String source) => _onMemoryWarning!(source);
}

MemoryBudgetController _controllerWith(
  _FakeMemoryBudgetReader reader, {
  DateTime Function()? readNow,
}) => MemoryBudgetController(
  reader: reader,
  // 시험 중 주기 재확인은 직접 부름
  refreshInterval: const Duration(hours: 1),
  readNow: readNow ?? DateTime.now,
)..startListeningMemoryWarnings();

/// #223 기기별 메모리 예산: 예산 > 등급, 경고 시 한 단계 낮춤, 재확인은 내리기만
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testRows('메모리 예산 등급 조절: 시작 선택, 경고 시 한 단계 낮춤, 재확인은 내리기만', <
    String,
    FutureOr<void> Function()
  >{
    '경고마다 한 단계 낮춤 > 저에서 멈춤, 경고 횟수·변경 이력 기록': () async {
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(9000);
      final MemoryBudgetController controller = _controllerWith(reader);
      final List<Map<String, Object?>> records = <Map<String, Object?>>[];
      controller.onRecordChanged = records.add;
      await controller.beginAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.high);
      for (final MemoryBudgetTier expected in <MemoryBudgetTier>[
        MemoryBudgetTier.medium,
        MemoryBudgetTier.low,
        MemoryBudgetTier.low,
      ]) {
        reader.sendWarning('iosMemoryWarning');
        expect(controller.currentTier, expected);
      }
      final Map<String, Object?> record = controller.analysisRecordJson!;
      expect(record['selectedTier'], 'high');
      expect(record['currentTier'], 'low');
      expect(record['budgetMb'], 9000);
      expect(record['memoryWarningCount'], 3);
      final List<Map<String, Object?>> changes =
          (record['tierChanges']! as List<Map<String, Object?>>);
      expect(
        changes.map((Map<String, Object?> change) => change['reason']),
        <String>[
          'analysisStart',
          'memoryWarning:iosMemoryWarning',
          'memoryWarning:iosMemoryWarning',
          // 저 등급에서 받은 세 번째 경고는 바닥: 멈춤 (#471)
          'pausedForMemory',
        ],
      );
      expect(records.last['memoryWarningCount'], 3);
      controller.endAnalysis();
    },
    '분석 중 재확인: 예산이 줄면 내리고, 늘어도 올리지 않음': () async {
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(9000);
      final MemoryBudgetController controller = _controllerWith(reader);
      await controller.beginAnalysis();
      reader.budgetMegabytes =
          MemoryBudgetTierTable.mediumMinimumBudgetMegabytes;
      await controller.refreshDuringAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.medium);
      reader.budgetMegabytes = 9000;
      await controller.refreshDuringAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.medium);
      controller.endAnalysis();
      // 다음 분석은 새로 읽은 예산으로 다시 고름
      await controller.beginAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.high);
      controller.endAnalysis();
    },
    '분석 직전 1분 안에 경고가 있었으면 시작 등급 한 단계 낮춤, 예산 못 읽으면 중': () async {
      DateTime now = DateTime(2026, 12, 6, 10);
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(9000);
      final MemoryBudgetController controller = _controllerWith(
        reader,
        readNow: () => now,
      );
      reader.sendWarning('androidTrimMemory:15');
      now = now.add(const Duration(seconds: 30));
      await controller.beginAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.medium);
      controller.endAnalysis();
      now = now.add(MemoryBudgetController.recentWarningWindow);
      reader.budgetMegabytes = null;
      await controller.beginAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.medium);
      controller.endAnalysis();
      // 직전 실행이 분석 중 꺼졌으면 경고 없이도 한 단계 낮춰 시작 (#496)
      reader.budgetMegabytes = 9000;
      controller.noteInterruptedPreviousRun();
      await controller.beginAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.medium);
      controller.endAnalysis();
    },
    '등급 올리기: 위 경계 + 여유가 10초 이어질 때만 한 단계, 중간에 끊기면 처음부터 (#471)': () async {
      DateTime now = DateTime(2026, 12, 16, 10);
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(1700);
      final MemoryBudgetController controller = _controllerWith(
        reader,
        readNow: () => now,
      );
      await controller.beginAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.medium);
      reader.budgetMegabytes = 2300;
      await controller.refreshDuringAnalysis();
      now = now.add(const Duration(seconds: 9));
      await controller.refreshDuringAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.medium);
      // 여유가 끊기면 시간을 처음부터 셈
      reader.budgetMegabytes = 1900;
      await controller.refreshDuringAnalysis();
      reader.budgetMegabytes = 2300;
      now = now.add(const Duration(seconds: 2));
      await controller.refreshDuringAnalysis();
      now = now.add(MemoryBudgetController.tierRaiseStableDuration);
      await controller.refreshDuringAnalysis();
      expect(controller.currentTier, MemoryBudgetTier.high);
      controller.endAnalysis();
    },
    '바닥 멈춤: 저 등급에서 예산 부족·경고면 멈추고 읽기는 기다림, 여유가 이어지면 스스로 이어 감, 취소는 바로 풀림 (#471)':
        () async {
          DateTime now = DateTime(2026, 12, 16, 10);
          final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(300);
          final MemoryBudgetController controller = _controllerWith(
            reader,
            readNow: () => now,
          );
          int releaseCount = 0;
          final AutoTrackRun run = AutoTrackRun()
            ..useMemoryPauseGate(
              isPaused: () => controller.isPausedForMemory.value,
              waitUntilResumed: controller.waitWhilePausedForMemory,
              releaseMemory: () async => releaseCount++,
            );
          await controller.beginAnalysis();
          expect(controller.currentTier, MemoryBudgetTier.low);
          await controller.refreshDuringAnalysis();
          expect(controller.isPausedForMemory.value, isTrue);
          // 멈춤 중 읽기는 끝나지 않음
          bool isReadDone = false;
          final Future<int> read = run
              .guard<int>(Future<int>.value(7), const Duration(seconds: 5))
              .then((int value) {
                isReadDone = true;
                return value;
              });
          await Future<void>.delayed(Duration.zero);
          expect(isReadDone, isFalse);
          // 진행 중이던 읽기가 끝나면 멈춘 동안 자원을 비움
          expect(releaseCount, 1);
          // 여유가 돌아와도 5초 이어져야 이어 감
          reader.budgetMegabytes = 900;
          await controller.refreshDuringAnalysis();
          now = now.add(MemoryBudgetController.resumeStableDuration);
          await controller.refreshDuringAnalysis();
          expect(controller.isPausedForMemory.value, isFalse);
          expect(await read, 7);
          // 바닥에서 받은 경고는 바로 멈추고, 경고 뒤 10초는 이어 가지 않음
          reader.sendWarning('androidTrimMemory:15');
          expect(controller.isPausedForMemory.value, isTrue);
          now = now.add(const Duration(seconds: 5));
          await controller.refreshDuringAnalysis();
          now = now.add(MemoryBudgetController.hardWarningQuietDuration);
          await controller.refreshDuringAnalysis();
          now = now.add(MemoryBudgetController.resumeStableDuration);
          await controller.refreshDuringAnalysis();
          expect(controller.isPausedForMemory.value, isFalse);
          // 멈춤 중 취소하면 기다리던 읽기가 바로 취소로 끝남
          reader.sendWarning('androidTrimMemory:15');
          final Future<int> cancelledRead = run.guard<int>(
            Completer<int>().future,
            const Duration(seconds: 5),
          );
          run.cancel();
          await expectLater(
            cancelledRead,
            throwsA(isA<AutoTrackCancelledException>()),
          );
          controller.endAnalysis();
          expect(controller.isPausedForMemory.value, isFalse);
        },
    '멈춤 한도: 10분 뒤에도 부족하면 기다리던 읽기를 메모리 부족으로 끝내고, 돌아와 있으면 이어 감 (#471)': () async {
      DateTime now = DateTime(2026, 12, 16, 10);
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(300);
      final MemoryBudgetController controller = _controllerWith(
        reader,
        readNow: () => now,
      );
      final AutoTrackRun run = AutoTrackRun()
        ..useMemoryPauseGate(
          isPaused: () => controller.isPausedForMemory.value,
          waitUntilResumed: controller.waitWhilePausedForMemory,
        );
      Future<int> readFrame() =>
          run.guard<int>(Future<int>.value(7), const Duration(seconds: 5));
      await controller.beginAnalysis();
      await controller.refreshDuringAnalysis();
      final Future<void> stoppedRead = expectLater(
        readFrame(),
        throwsA(isA<AutoTrackOutOfMemoryException>()),
      );
      now = now.add(MemoryBudgetController.maximumPauseDuration);
      await controller.refreshDuringAnalysis();
      await stoppedRead;
      expect(run.isStoppedForMemory, isTrue);
      expect(
        AutoTrackFailureClassifier.classify(
          const AutoTrackOutOfMemoryException(),
        ),
        FailureReason.lowMemory,
      );
      controller.endAnalysis();
      // 한도 시점에 메모리가 돌아와 있으면 이어 감
      await controller.beginAnalysis();
      await controller.refreshDuringAnalysis();
      reader.budgetMegabytes = 900;
      now = now.add(MemoryBudgetController.maximumPauseDuration);
      await controller.refreshDuringAnalysis();
      expect(controller.isPausedForMemory.value, isFalse);
      controller.endAnalysis();
    },
    '현장 피드백 debug.json: 선택 등급·예산·경고 횟수·변경 이력 (분석 중 세션에만)': () async {
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(9000);
      final MemoryBudgetController controller = _controllerWith(reader);
      final FieldDebugRecorder recorder = FieldDebugRecorder();
      controller.onRecordChanged = recorder.recordMemoryBudget;
      final FieldDebugSession session = recorder.beginAnalysis(
        videoPath: '/videos/swing.mp4',
        modeName: 'best',
      );
      await controller.beginAnalysis();
      reader.sendWarning('androidLowMemory');
      final Map<String, Object?> memoryBudget =
          session.toDebugJson()['memoryBudget']! as Map<String, Object?>;
      expect(memoryBudget['selectedTier'], 'high');
      expect(memoryBudget['currentTier'], 'medium');
      expect(memoryBudget['budgetMb'], 9000);
      expect(memoryBudget['memoryWarningCount'], 1);
      expect(memoryBudget['tierChanges'], hasLength(2));
      controller.endAnalysis();
    },
    '분석 기기 기록: 단계마다 읽어 발열 변화·온도·CPU 시간을 한 줄로 (#1001)': () async {
      final List<Map<Object?, Object?>> replies = <Map<Object?, Object?>>[
        <Object?, Object?>{'platform': 'android', 'thermalState': 0, 'batteryTemperatureC': 30.1, 'cpuTimeMs': 1000},
        <Object?, Object?>{'platform': 'android', 'thermalState': 2, 'batteryTemperatureC': 35.4, 'cpuTimeMs': 5000},
      ];
      final AnalysisDeviceTrace trace = AnalysisDeviceTrace(
        () async => DeviceMemoryBudget.fromPlatformReply(replies.removeAt(0)),
      );
      await trace.finishStage('model', await trace.sample());
      expect(
        trace.describe(),
        'thermal=0>2 batteryC=30.1>35.4 cpuMs=4000 stageCpuMs=model:4000',
      );
    },
    '발열 안내 값: 분석이 끝나면 내리고 다음 분석은 자기가 읽은 값만 (#517)': () async {
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(1000)
        ..thermalState = 3;
      final MemoryBudgetController controller = _controllerWith(reader);
      await controller.beginAnalysis();
      expect(controller.isDeviceHot.value, isTrue);
      controller.endAnalysis();
      expect(controller.isDeviceHot.value, isFalse);
      reader.thermalState = null;
      await controller.beginAnalysis();
      expect(controller.isDeviceHot.value, isFalse);
      controller.endAnalysis();
    },
    '서비스 연결: 분석 중 run 이 지금 등급 값을 읽고, 끝나면 분석 밖 경고는 기록에 안 셈': () async {
      final _FakeMemoryBudgetReader reader = _FakeMemoryBudgetReader(100);
      final MemoryBudgetController controller = _controllerWith(reader);
      final SyntheticSwingSource source = SyntheticSwingSource(
        const SyntheticSwingScene(impactTimes: <double>[2.0]),
      );
      final AutoTrackRun run = AutoTrackRun();
      await AutoTrackService(
        memoryBudgetController: controller,
      ).analyze(frameSource: source, audioSource: source, run: run);
      expect(run.memoryBudgetSettings, MemoryBudgetTierTable.lowSettings);
      reader.sendWarning('iosMemoryWarning');
      // 분석이 끝나 경고 횟수는 다음 분석 기록에 들어가지 않음
      expect(controller.analysisRecordJson!['memoryWarningCount'], 0);
    },
  });


}
