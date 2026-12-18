import 'dart:async';
import 'dart:typed_data';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/data/encoded_frame_cache.dart';
import 'package:ballpen_shot/features/auto_track/data/sequential_decoder_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_resource_releaser.dart';
import 'package:ballpen_shot/features/auto_track/domain/device_memory_budget.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier.dart';
import 'package:ballpen_shot/features/auto_track/domain/memory_budget_tier_table.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_recorder.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_debug_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'sequential_decoder_fakes.dart';
import 'synthetic_swing_source.dart';

/// 시험용 메모리 읽기: 정해 둔 예산(MB, null 이면 못 읽음), 경고는 시험이 직접 보냄
class _FakeMemoryBudgetReader implements MemoryBudgetReader {
  _FakeMemoryBudgetReader(this.budgetMegabytes);

  int? budgetMegabytes;
  void Function(String source)? _onMemoryWarning;

  @override
  Future<DeviceMemoryBudget?> readMemoryBudget() async {
    final int? budget = budgetMegabytes;
    if (budget == null) return null;
    return DeviceMemoryBudget(
      platformName: DeviceMemoryBudget.iosPlatformName,
      availableMegabytes: budget,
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

// 등급이 바꿔도 되는 값 (속도·메모리만): 여기 없는 키가 등급표에 생기면 판정 값이 섞인 것
const Set<String> _speedOnlySettingKeys = <String>{
  'flightPrefetchChunkCount',
  'concurrentFootRegionCount',
  'sequentialScaledBatchFrames',
  'sequentialSourceBatchFrames',
  'sequentialScaledCacheBytes',
  'sequentialSourceCacheBytes',
  'maximumDecoderSessionCount',
};

/// 결과 지문 (확인·후보 타구의 시각·점·판정값 전부)
List<String> _fingerprintOf(AutoTrackResult result) => <String>[
  for (final AutoTrackCandidate shot in <AutoTrackCandidate>[
    ...result.confirmedShots,
    ...result.possibleShots,
  ])
    '${shot.impactTime.inMicroseconds} ${shot.confidence} ${shot.kind.name} '
        '${shot.points.map((point) => '${point.time.inMicroseconds}:${point.position}').join(',')} '
        '${shot.launchPoints.map((point) => point.position).join(',')} '
        '${shot.clickScore} ${shot.screenSpeedDiametersPerSecond}',
];

/// 시험용 합성 소스 + 자원 반환 횟수 기록
class _ReleaseCountingSwingSource extends SyntheticSwingSource
    implements SwingResourceReleaser {
  _ReleaseCountingSwingSource(super.scene);

  int releaseCount = 0;

  @override
  Future<void> releaseAnalysisResources() async => releaseCount++;
}

/// #223 기기별 메모리 예산: 예산 > 등급, 경고 시 한 단계 낮춤, 등급이 판정 결과를 바꾸지 않음
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testRows('메모리 예산 > 등급 선택과 예산 계산', <String, FutureOr<void> Function()>{
    '예산 MB > 등급: 경계 이상이면 그 등급, 못 읽으면 중': () {
      const int high = MemoryBudgetTierTable.highMinimumBudgetMegabytes;
      const int medium = MemoryBudgetTierTable.mediumMinimumBudgetMegabytes;
      final Map<int?, MemoryBudgetTier> expectedTierByBudget =
          <int?, MemoryBudgetTier>{
            null: MemoryBudgetTier.medium,
            0: MemoryBudgetTier.low,
            medium - 1: MemoryBudgetTier.low,
            medium: MemoryBudgetTier.medium,
            high - 1: MemoryBudgetTier.medium,
            high: MemoryBudgetTier.high,
            high * 4: MemoryBudgetTier.high,
          };
      for (final MapEntry<int?, MemoryBudgetTier> row
          in expectedTierByBudget.entries) {
        expect(
          MemoryBudgetTierTable.selectTier(row.key),
          row.value,
          reason: '${row.key}',
        );
      }
    },
    '한 단계 낮춤: 고 > 중 > 저 > 저': () {
      expect(MemoryBudgetTier.high.lowerTier, MemoryBudgetTier.medium);
      expect(MemoryBudgetTier.medium.lowerTier, MemoryBudgetTier.low);
      expect(MemoryBudgetTier.low.lowerTier, MemoryBudgetTier.low);
    },
    '기기 원값 > 예산: iOS 남은 한도(0 이면 물리 RAM 절반), Android 문턱까지 남은 양(lowMemory 면 0)':
        () {
          expect(
            DeviceMemoryBudget.fromPlatformReply(<Object?, Object?>{
              'platform': 'ios',
              'availableMb': 2400,
              'physicalMb': 6000,
            })!.budgetMegabytes,
            2400,
          );
          expect(
            DeviceMemoryBudget.fromPlatformReply(<Object?, Object?>{
              'platform': 'ios',
              'availableMb': 0,
              'physicalMb': 6000,
            })!.budgetMegabytes,
            3000,
          );
          expect(
            DeviceMemoryBudget.fromPlatformReply(<Object?, Object?>{
              'platform': 'android',
              'availableMb': 5000,
              'thresholdMb': 800,
              'isLowMemory': false,
            })!.budgetMegabytes,
            4200,
          );
          expect(
            DeviceMemoryBudget.fromPlatformReply(<Object?, Object?>{
              'platform': 'android',
              'availableMb': 5000,
              'thresholdMb': 800,
              'isLowMemory': true,
            })!.budgetMegabytes,
            0,
          );
          expect(DeviceMemoryBudget.fromPlatformReply(null), isNull);
        },
  });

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

  testRows('등급은 판정 결과를 바꾸지 않음 (속도 값만)', <String, FutureOr<void> Function()>{
    '등급표 값은 속도·메모리 키만 (판정 값 섞임 방지), 고 = 예산 관리 없음 고정값': () {
      for (final MemoryBudgetTier tier in MemoryBudgetTier.values) {
        expect(
          MemoryBudgetTierTable.settingsOf(tier).toJson().keys.toSet(),
          _speedOnlySettingKeys,
          reason: tier.name,
        );
      }
      expect(
        MemoryBudgetTierTable.unmanagedSettings,
        same(MemoryBudgetTierTable.highSettings),
      );
    },
    '등급 저·중·고로 같은 영상 분석: 결과 지문 전부 같음': () async {
      const SyntheticSwingScene scene = SyntheticSwingScene(
        durationSeconds: 6,
        impactTimes: <double>[2.0, 4.5],
      );
      Future<List<String>> analyzeWith(
        MemoryBudgetTierSettings settings,
      ) async {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        final AutoTrackRun run = AutoTrackRun()
          ..useMemoryBudget(() => settings);
        return _fingerprintOf(
          await const AutoTrackService().analyze(
            frameSource: source,
            audioSource: source,
            run: run,
          ),
        );
      }

      final List<String> unmanaged = await analyzeWith(
        MemoryBudgetTierTable.unmanagedSettings,
      );
      expect(unmanaged, isNotEmpty);
      for (final MemoryBudgetTier tier in MemoryBudgetTier.values) {
        expect(
          await analyzeWith(MemoryBudgetTierTable.settingsOf(tier)),
          unmanaged,
          reason: tier.name,
        );
      }
    },
    '순차 디코더 저 등급(작은 묶음·캐시, 세션 1개): 화소는 고와 같고 네이티브에 세션 상한 전달': () async {
      const PixelRegion region = PixelRegion(
        left: 3,
        top: 5,
        width: 4,
        height: 6,
      );
      final List<int> frames = <int>[
        for (int frame = 0; frame < 24; frame++) frame,
      ];
      Future<(List<List<int>>, List<Map<Object?, Object?>>)> readWith(
        MemoryBudgetTier tier,
      ) async {
        final List<Map<Object?, Object?>> calls = installFakeSequentialNative();
        final SequentialDecoderSwingSource source = createSequentialSource(
          CountingThumbnailSource(),
          memoryBudgetSettings: MemoryBudgetTierTable.settingsOf(tier),
        );
        final List<GrayFrame> gray = await source.readGrayFrames(
          frames,
          syntheticVideoInfo,
        );
        final List<RgbPlane> color = await source.readColorRegionFrames(
          frames,
          syntheticVideoInfo,
          region,
        );
        return (
          <List<int>>[
            for (final GrayFrame frame in gray) frame.pixels,
            for (final RgbPlane plane in color) plane.rgb,
          ],
          calls,
        );
      }

      final (List<List<int>> highPixels, _) = await readWith(
        MemoryBudgetTier.high,
      );
      final (List<List<int>> lowPixels, List<Map<Object?, Object?>> lowCalls) =
          await readWith(MemoryBudgetTier.low);
      expect(lowPixels, highPixels);
      expect(
        lowCalls
            .map((Map<Object?, Object?> call) => call['maximumSessionCount'])
            .toSet(),
        <int>{MemoryBudgetTierTable.lowSettings.maximumDecoderSessionCount},
      );
    },
  });

  testRows('분석 끝 자원 반환: 작업 사이 메모리가 남지 않음', <String, FutureOr<void> Function()>{
    '끝난 guard 는 run 에 남지 않음 (값·오류·시간 초과), 취소는 기다리는 읽기만 끊음': () async {
      final AutoTrackRun run = AutoTrackRun();
      for (int index = 0; index < 50; index++) {
        await run.guard(Future<int>.value(index), const Duration(seconds: 5));
      }
      await expectLater(
        run.guard<int>(
          Future<int>.error(StateError('read failed')),
          const Duration(seconds: 5),
        ),
        throwsStateError,
      );
      await expectLater(
        run.guard<int>(
          Completer<int>().future,
          const Duration(milliseconds: 1),
        ),
        throwsA(isA<AutoTrackFailedException>()),
      );
      expect(run.pendingGuardCount, 0);
      final Future<int> waiting = run.guard<int>(
        Completer<int>().future,
        const Duration(seconds: 5),
      );
      expect(run.pendingGuardCount, 1);
      run.cancel();
      await expectLater(waiting, throwsA(isA<AutoTrackCancelledException>()));
      expect(run.pendingGuardCount, 0);
    },
    '분석이 끝나면 소스 자원 반환 1회 (성공·취소 공통, 같은 소스는 한 번)': () async {
      for (final bool isCancelledBeforeStart in <bool>[false, true]) {
        final _ReleaseCountingSwingSource source = _ReleaseCountingSwingSource(
          const SyntheticSwingScene(impactTimes: <double>[2.0]),
        );
        final AutoTrackRun run = AutoTrackRun();
        if (isCancelledBeforeStart) run.cancel();
        final Future<AutoTrackResult> analyzing = AutoTrackService().analyze(
          frameSource: source,
          audioSource: source,
          run: run,
        );
        if (isCancelledBeforeStart) {
          await expectLater(analyzing, throwsA(anything));
        } else {
          await analyzing;
        }
        expect(
          source.releaseCount,
          1,
          reason: 'cancelled=$isCancelledBeforeStart',
        );
      }
    },
    '프레임 캐시 clear: 보관분을 버려 다음 요청은 다시 읽음': () async {
      final EncodedFrameCache cache = EncodedFrameCache(
        maximumBatchFrames: 4,
        maximumStoredBytes: 1 << 20,
      );
      Future<List<Uint8List>> fetch(List<int> frames) async => <Uint8List>[
        for (final int frame in frames) Uint8List.fromList(<int>[frame]),
      ];
      await cache.read(<int>[1], fetch);
      await cache.read(<int>[1], fetch);
      expect(cache.nativeCallCount, 1);
      cache.clear();
      final List<Uint8List> reread = await cache.read(<int>[1], fetch);
      expect(cache.nativeCallCount, 2);
      expect(reread.single, <int>[1]);
    },
  });
}
