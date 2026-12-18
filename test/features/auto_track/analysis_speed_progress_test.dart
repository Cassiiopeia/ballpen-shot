import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/application/auto_track_progress_meter.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/encoded_frame_cache.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_change_gate.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

/// #166 읽기 묶음 캐시 + 진행률·남은 시간 신호
void main() {
  testRows('인코딩 프레임 캐시와 진행 신호', <String, Future<void> Function()>{
    '예고된 프레임은 한 번에 묶어 읽고 다시 읽으면 재사용': () async {
      final List<List<int>> nativeCalls = <List<int>>[];
      final EncodedFrameCache cache = EncodedFrameCache(
        maximumBatchFrames: 6,
        maximumStoredBytes: 1 << 20,
      );
      Future<List<Uint8List>> fetch(List<int> frames) async {
        nativeCalls.add(frames);
        return <Uint8List>[
          for (final int frame in frames) Uint8List.fromList(<int>[frame]),
        ];
      }

      cache.plan(<int>[10, 11, 12, 13, 14, 15, 16, 17]);
      final List<Uint8List> first = await cache.read(<int>[10, 11], fetch);
      final List<Uint8List> second = await cache.read(<int>[11, 12, 13], fetch);
      final List<Uint8List> third = await cache.read(<int>[16, 17], fetch);
      expect(nativeCalls, <List<int>>[
        <int>[10, 11, 12, 13, 14, 15],
        <int>[16, 17],
      ]);
      expect(
        <int>[
          for (final Uint8List bytes in <Uint8List>[
            ...first,
            ...second,
            ...third,
          ])
            bytes.single,
        ],
        <int>[10, 11, 11, 12, 13, 16, 17],
      );
    },
    '보관 상한을 넘으면 오래 안 쓴 프레임부터 버리고 다시 읽음': () async {
      int fetchedFrames = 0;
      final EncodedFrameCache cache = EncodedFrameCache(
        maximumBatchFrames: 1,
        maximumStoredBytes: 2,
      );
      Future<List<Uint8List>> fetch(List<int> frames) async {
        fetchedFrames += frames.length;
        return <Uint8List>[for (final int _ in frames) Uint8List(1)];
      }

      for (final int frame in <int>[1, 2, 3, 1]) {
        await cache.read(<int>[frame], fetch);
      }
      expect(fetchedFrames, 4);
    },
    '진행률은 줄지 않고 작업 구간을 끝난 작업만큼 채움, 남은 시간은 속도 기준': () async {
      int nowMilliseconds = 0;
      final AutoTrackProgressMeter meter = AutoTrackProgressMeter(
        elapsedMilliseconds: () => nowMilliseconds,
      );
      meter.beginWork(
        AutoTrackStage.findingBall,
        start: 0.1,
        end: 0.5,
        plannedUnits: 10,
      );
      nowMilliseconds = 10000;
      final AutoTrackProgressEstimate half = meter.completeWork(5);
      expect(half.fraction, closeTo(0.3, 1e-9));
      // 10초에 30% > 남은 약 23.3초
      expect(half.remaining!.inMilliseconds, closeTo(23333, 1));
      expect(
        meter.accept(AutoTrackStage.findingBall, 0.2).fraction,
        half.fraction,
      );
      // 계획을 넘으면 빌린 몫(끝 0.5 + 남은 0.5 의 절반) 안에서 계속 참
      final AutoTrackProgressEstimate over = meter.completeWork(50);
      expect(over.fraction, inExclusiveRange(half.fraction, 0.75));
      expect(
        meter.accept(AutoTrackStage.buildingTrajectory, 1).remaining,
        Duration.zero,
      );
    },
    '작업 구간이 앞 단계보다 느리면 남은 시간은 구간 실측 속도 기준 (#211 기기 비행 단계)': () async {
      // 앞 단계 40초에 0.42, 비행 구간 0.42~0.95 를 작업 280개 x 0.6초
      int nowMilliseconds = 40000;
      final AutoTrackProgressMeter meter = AutoTrackProgressMeter(
        elapsedMilliseconds: () => nowMilliseconds,
      );
      meter.accept(AutoTrackStage.findingBall, 0.42);
      meter.beginWork(
        AutoTrackStage.buildingTrajectory,
        start: 0.42,
        end: 0.95,
        plannedUnits: 280,
      );
      AutoTrackProgressEstimate? estimate;
      for (int unit = 1; unit <= 30; unit++) {
        nowMilliseconds += 600;
        estimate = meter.completeWork(1);
      }
      // 구간 남은 250개 x 0.6초 = 150초 (전체 평균 속도 외삽이면 약 62초)
      expect(estimate!.remaining!.inMilliseconds, closeTo(150000, 15000));
    },
    '변화 감지 게이트: 허용 위치에서 같은 입력은 재사용, 바뀐 입력·비허용 위치는 추론': () async {
      int predictions = 0;
      final ModelInputChangeGate gate = ModelInputChangeGate();
      Future<Float32List> infer(double value, {required bool isAllowed}) =>
          gate.infer(
            Float32List.fromList(<double>[value, 0.5]),
            isReuseAllowed: isAllowed,
            predict: () async {
              predictions++;
              return Float32List.fromList(<double>[value]);
            },
          );
      await infer(0.2, isAllowed: true);
      expect((await infer(0.2, isAllowed: true)).single, closeTo(0.2, 1e-6));
      await infer(0.2, isAllowed: false);
      expect((await infer(0.9, isAllowed: true)).single, closeTo(0.9, 1e-6));
      expect(predictions, 3);
      expect(
        ModelInputChangeGate.isReuseAllowedFrame(30, <double>[1.5], 30),
        isFalse,
      );
    },
    '계획 안 진행률은 그대로, 넘긴 뒤 프레임마다 전진, 100%는 마지막만 (#381)': () async {
      final AutoTrackProgressMeter meter = AutoTrackProgressMeter(
        elapsedMilliseconds: () => 10000,
      );
      meter.beginWork(
        AutoTrackStage.confirmingImpact,
        start: 0.5,
        end: 0.6,
        plannedUnits: 280,
      );
      double previous = 0.5;
      for (int units = 1; units <= 2000; units++) {
        final double next = meter.completeWork(1).fraction;
        if (units <= 280) {
          expect(next, 0.5 + (0.6 - 0.5) * math.min(0.98, units / 280));
        } else {
          expect(next, greaterThan(previous));
          expect(next, lessThan(0.7));
        }
        previous = next;
      }
      // 다음 구간: 시작이 뒤처져도 첫 작업부터 전진
      expect(
        meter
            .beginWork(
              AutoTrackStage.confirmingImpact,
              start: 0.6,
              end: 0.7,
              plannedUnits: 10,
            )
            .fraction,
        previous,
      );
      final double next = meter.completeWork(1).fraction;
      expect(next, greaterThan(previous));
      expect(
        meter.accept(AutoTrackStage.buildingTrajectory, 0.97).fraction,
        lessThan(1),
      );
      expect(meter.accept(AutoTrackStage.buildingTrajectory, 1).fraction, 1);
    },
  });
}
