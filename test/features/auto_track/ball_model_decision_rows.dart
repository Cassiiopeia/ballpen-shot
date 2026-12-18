import 'dart:async';
import 'dart:typed_data';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_color_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_band_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_crop_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_shot_decider.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_chain_summary.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_persistence.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'synthetic_swing_source.dart';

/// 컬러 영역 읽기가 실패하는 소스 (모델 경로 실패 > 규칙 방식 물러남 확인)
class _ColorFailingSource extends SyntheticSwingSource
    implements SwingColorRegionSource {
  _ColorFailingSource(super.scene);

  @override
  Future<SourceSize> readSourceSize() async => (width: 640, height: 360);

  @override
  Future<List<RegionFrame>> readRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => throw StateError('no region');

  @override
  Future<List<RgbPlane>> readColorRegionFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
    PixelRegion region,
  ) => throw StateError('no color region');
}

/// 소리 점수만 주는 모델 실행기 (히트맵 요청은 오지 않아야 함), 히트맵 세션 사용 범위 기록
class _SoundOnlyRuntime implements BallModelRuntime {
  @override
  Future<void> releaseIdleSessions() async {}

  // 사용 범위 시작 횟수, 아직 안 끝난 범위 수
  int heatmapScopeStartCount = 0;
  int openHeatmapScopeCount = 0;

  @override
  String get threadSettingLabel => 'sound only';

  @override
  String get acceleratorLabel => 'sound only';

  @override
  Future<Float32List> predictHeatmap(
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  }) => throw StateError('heatmap not expected');

  @override
  Future<double> scoreImpactSound(Float32List logMel) async => 0.9;

  @override
  Future<T> useHeatmapSessions<T>(Future<T> Function() analysis) async {
    heatmapScopeStartCount++;
    openHeatmapScopeCount++;
    try {
      return await analysis();
    } finally {
      openHeatmapScopeCount--;
    }
  }
}

// 비행 요약: 점 수만 다르게 (위로 거리·봉우리 평균은 후보 필터 통과 값)
BallModelEvent _event(int frame, double sound, int flightPoints) =>
    BallModelEvent(
      departureFrame: frame,
      restScore: 0.9,
      soundScore: sound,
      flight: FlightChainSummary(
        pointCount: flightPoints,
        risePixels: 100,
        meanPeak: 0.6,
      ),
    );

/// 확인 행 (학습 모델 경로 표 ball_model_path_test.dart 에서 함께 실행, 시험 수 예산 #109)
TestRows ballModelDecisionRows() {
  return <String, FutureOr<void> Function()>{
    '판정 D: R+소리 확정(같은 스윙은 비행 있는 쪽 1개), R+비행 필터 통과 후보, 나머지 버림': () {
      final BallModelEvent sound = _event(100, 0.9, 0);
      final BallModelEvent sameSwing = _event(110, 0.6, 20);
      final BallModelEvent flightOnly = _event(300, 0.1, 12);
      final BallModelEvent restOnly = _event(500, 0.2, 1);
      // 비행 3~7점: 비행 있음이지만 후보 필터(8점) 미달
      final BallModelEvent shortFlight = _event(700, 0.1, 5);
      final BallModelEvent flightNearConfirmed = _event(104, 0.2, 30);
      final Map<BallModelEvent, BallModelVerdict> verdicts =
          BallModelShotDecider.decide(<BallModelEvent>[
            restOnly,
            flightOnly,
            sameSwing,
            sound,
            flightNearConfirmed,
            shortFlight,
          ]);
      expect(verdicts[sameSwing], BallModelVerdict.confirmed);
      expect(verdicts[sound], BallModelVerdict.rejected);
      expect(verdicts[flightOnly], BallModelVerdict.possible);
      expect(verdicts[restOnly], BallModelVerdict.rejected);
      expect(verdicts[flightNearConfirmed], BallModelVerdict.rejected);
      expect(verdicts[shortFlight], BallModelVerdict.rejected);
    },
    '점수순 처리 중 정해진 확정은 전체 판정의 확정과 같고, 같은 점수가 남았으면 정하지 않음 (#314)': () {
      // 소리 점수 높은 순: 같은 스윙 2개, 같은 점수 2개(정지 점수로 순위가 갈림)
      final List<BallModelEvent> ordered = <BallModelEvent>[
        _event(100, 0.99, 0),
        _event(108, 0.95, 0),
        _event(400, 0.8, 0),
        _event(405, 0.8, 0),
        _event(900, 0.6, 0),
      ];
      final Map<BallModelEvent, BallModelVerdict> verdicts =
          BallModelShotDecider.decide(ordered);
      final Set<BallModelEvent> settled = <BallModelEvent>{};
      for (int count = 1; count <= ordered.length; count++) {
        settled.addAll(
          BallModelShotDecider.findSettledConfirmed(
            ordered.sublist(0, count),
            highestRemainingSoundScore: count < ordered.length
                ? ordered[count].soundScore
                : null,
          ),
        );
        if (count == 3) expect(settled, <BallModelEvent>{ordered.first});
      }
      expect(settled, <BallModelEvent>{
        for (final BallModelEvent event in ordered)
          if (verdicts[event] == BallModelVerdict.confirmed) event,
      });
    },
    '구간·잔존 (sweep.tile_starts, sweep_eval.merge, is_rest_ball_remaining 원본 값)':
        () {
          expect(RestBallPersistence.sweepTileStarts(300), <int>[
            1,
            41,
            81,
            121,
            161,
            201,
            241,
          ]);
          // 점수 같은 사건은 먼저 들어온 쪽 유지 (원본 안정 정렬)
          final List<(int, double)> merged =
              RestBallPersistence.mergeSweepEvents(
                <(int, double)>[(100, 0.8), (102, 0.9), (110, 0.7), (112, 0.7)],
                departureOf: ((int, double) event) => event.$1,
                scoreOf: ((int, double) event) => event.$2,
              );
          expect(merged, <(int, double)>[(102, 0.9), (110, 0.7)]);
          final List<RestBallSpot> rests = <RestBallSpot>[
            (x: 510, y: 1500, startFrame: 170),
            (x: 600, y: 1500, startFrame: 130),
          ];
          bool isRemaining(double persistSeconds) =>
              RestBallPersistence.isRestBallRemaining(
                departureFrame: 100,
                x: 500,
                y: 1500,
                rests: rests,
                framesPerSecond: 30,
                persistSeconds: persistSeconds,
              );
          expect(isRemaining(20), isTrue);
          expect(isRemaining(2), isFalse);
        },
    '크롭 계획: 가까운 봉우리는 한 크롭, 위치·크기 8의 배수, 안쪽은 띠 안': () {
      final List<ModelCrop> crops = AddressCropPlanner.planCrops(
        <HeatmapPeak>[
          const HeatmapPeak(x: 100, y: 200, probability: 0.9),
          const HeatmapPeak(x: 120, y: 210, probability: 0.5),
          const HeatmapPeak(x: 5, y: 470, probability: 0.6),
        ],
        bandWidth: 536,
        bandHeight: 480,
      );
      expect(crops, hasLength(2));
      for (final ModelCrop crop in crops) {
        expect(crop.left % 8 + crop.top % 8, 0);
        expect(crop.innerLeft, greaterThanOrEqualTo(crop.left));
        expect(crop.innerTop + crop.innerHeight, lessThanOrEqualTo(480));
        expect(crop.left + crop.width, lessThanOrEqualTo(536));
      }
      expect(crops.first.innerLeft, 100 - 16);
      expect(crops.first.innerWidth, 120 - 100 + 2 * 16 + 1);
      expect(crops.last.left, 0);
    },
    '띠 계획: 1080x1920 > 가운데 1072x960, 이동 변환을 덮는 읽기 영역': () {
      final PixelRegion band = AddressBandPlanner.bandOf(1080, 1920);
      expect(
        <int>[band.left, band.top, band.width, band.height],
        <int>[4, 960, 1072, 960],
      );
      final PixelRegion readArea = AddressBandPlanner.readAreaOf(
        band,
        <PlaneTransform>[
          PlaneTransform.identity,
          PlaneTransform.translation(-10, 6),
        ],
        width: 1080,
        height: 1920,
      );
      expect(
        <int>[readArea.left, readArea.top, readArea.width, readArea.height],
        <int>[0, 958, 1078, 962],
      );
    },
    '모델 경로가 실패하면 로그를 남기고 규칙 방식 결과, 히트맵 세션 사용 범위는 끝남': () async {
      final _ColorFailingSource source = _ColorFailingSource(
        const SyntheticSwingScene(impactTimes: <double>[2.0]),
      );
      final _SoundOnlyRuntime runtime = _SoundOnlyRuntime();
      final AutoTrackResult result = await AutoTrackService(
        ballModelRuntime: runtime,
      ).analyze(frameSource: source, audioSource: source, run: AutoTrackRun());
      expect(result.confirmedShots, hasLength(1));
      // 실패해도 분석 1건 = 사용 범위 1번, 끝나면 열린 범위 없음 (#205)
      expect(runtime.heatmapScopeStartCount, 1);
      expect(runtime.openHeatmapScopeCount, 0);
      expect(
        AppLogger.recentLines().any(
          (String line) => line.contains('model path failed > rule fallback'),
        ),
        isTrue,
      );
    },
  };
}
