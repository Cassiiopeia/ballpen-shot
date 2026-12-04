import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_band_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_crop_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_window_registration.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_event_finder.dart';

/// 창 하나의 최고 사건: 정지 공 이탈(창 첫 프레임 기준 좌표), 타구음 점수, 창 프레임 번호와 변환(기준 > 프레임)
class AddressWindowEvent {
  const AddressWindowEvent({
    required this.event,
    required this.soundSeconds,
    required this.soundScore,
    required this.frames,
    required this.transforms,
  });

  final RestBallEvent event;
  // 타구음 후보 시각 (영상 시간축, 초)
  final double soundSeconds;
  final double soundScore;
  final List<int> frames;
  final List<PlaneTransform> transforms;

  /// 창 기준 좌표 정지 공 > 그 프레임 화면 좌표 (창 밖 프레임은 가장 가까운 끝 변환)
  ({double x, double y}) restPointAt(int frame) {
    final int position = (frame - frames.first).clamp(0, frames.length - 1);
    return transforms[position].apply(event.x, event.y);
  }
}

/// 띠 정렬 입력: 원본 영역 묶음, 각 변환, 기준 좌표 띠
typedef _BandAlignInput = ({
  List<RgbPlane> sources,
  List<PlaneTransform> transforms,
  PixelRegion band,
});

/// 어드레스 모드 창 하나 (원본: m5_test_score.window_events): 창 -1.5s~+1.0s > 지면 보정 > 발밑 띠 1/2 정렬
/// > 거친 탐색(5프레임 간격 띠 전체) > 정지 공 주변 크롭 전 프레임 추론 > S3 소리 모드 최고 사건
abstract final class AddressModelStage {
  // 원본과 같이 창 프레임이 이보다 적으면 건너뜀
  static const int minimumWindowFrames = 10;

  static Future<AddressWindowEvent?> analyzeWindow(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required double soundSeconds,
    required double soundScore,
  }) async {
    final double framesPerSecond = reader.videoInfo.framesPerSecond;
    final int center = (soundSeconds * framesPerSecond).round();
    final ({int first, int last}) allowed =
        RestBallEventFinder.findAllowedDepartureRange(center, framesPerSecond);
    final List<int> frames = _windowFrames(reader, center, allowed.last);
    if (frames.length < minimumWindowFrames) return null;
    final List<PlaneTransform> transforms =
        await compute(AddressWindowRegistration.register, (
          motionFrames: await reader.readMotionFrames(frames),
          motionScale: BallModelReader.motionScale,
        ));
    final PixelRegion band = AddressBandPlanner.bandOf(
      reader.sourceSize.width,
      reader.sourceSize.height,
    );
    final List<RgbPlane> halves = await _readAlignedHalves(
      reader,
      frames,
      transforms,
      band,
    );
    final int lastAllowedPosition = math.min(
      frames.length - 2,
      allowed.last - frames.first,
    );
    final List<ModelCrop> crops = AddressCropPlanner.planCrops(
      await _findCoarsePeaks(runtime, halves, lastAllowedPosition),
      bandWidth: halves.first.width,
      bandHeight: halves.first.height,
    );
    RestBallEvent? best;
    for (final ModelCrop crop in crops) {
      final List<RestBallEvent> events = RestBallEventFinder.findEvents(
        heatmaps: await _inferCropFrames(runtime, halves, crop),
        frameNumbers: frames,
        originX:
            (band.left + crop.innerLeft * BallModelSettings.addressDownscale)
                .toDouble(),
        originY: (band.top + crop.innerTop * BallModelSettings.addressDownscale)
            .toDouble(),
        downscale: BallModelSettings.addressDownscale,
        restThreshold: BallModelSettings.restThreshold,
        goneThreshold: BallModelSettings.goneThreshold,
        allowedFirstFrame: allowed.first,
        allowedLastFrame: allowed.last,
        returnFrames: BallModelSettings.returnFrames,
      );
      if (events.isNotEmpty &&
          (best == null || events.first.score > best.score)) {
        best = events.first;
      }
    }
    if (best == null) return null;
    return AddressWindowEvent(
      event: best,
      soundSeconds: soundSeconds,
      soundScore: soundScore,
      frames: frames,
      transforms: transforms,
    );
  }

  /// 창 프레임: 첫 = max(1, 중심 - 1.5s), 끝 = min(영상 끝, 중심 + 1.0s, 허용 끝 + 재등장 확인 + 이웃 2장)
  static List<int> _windowFrames(
    BallModelReader reader,
    int center,
    int allowedLast,
  ) {
    final double framesPerSecond = reader.videoInfo.framesPerSecond;
    final int first = math.max(
      BallModelSettings.firstReadableFrame,
      center -
          (BallModelSettings.windowBeforeSeconds * framesPerSecond).round(),
    );
    final int last = math.min(
      reader.lastFrame,
      math.min(
        center +
            (BallModelSettings.windowAfterSeconds * framesPerSecond).round(),
        allowedLast + BallModelSettings.returnFrames + 2,
      ),
    );
    return <int>[for (int frame = first; frame <= last; frame++) frame];
  }

  /// 띠 읽기 영역 원본 RGB > 묶음마다 별도 isolate 에서 정렬·축소 (원본 띠 전체를 쌓지 않음)
  static Future<List<RgbPlane>> _readAlignedHalves(
    BallModelReader reader,
    List<int> frames,
    List<PlaneTransform> transforms,
    PixelRegion band,
  ) async {
    final PixelRegion readArea = AddressBandPlanner.readAreaOf(
      band,
      transforms,
      width: reader.sourceSize.width,
      height: reader.sourceSize.height,
    );
    final List<RgbPlane> halves = <RgbPlane>[];
    const int chunk = BallModelReader.colorChunkFrames;
    for (int start = 0; start < frames.length; start += chunk) {
      final int end = math.min(start + chunk, frames.length);
      halves.addAll(
        await compute(_alignBand, (
          sources: await reader.readColorFrames(
            frames.sublist(start, end),
            readArea,
          ),
          transforms: transforms.sublist(start, end),
          band: band,
        )),
      );
    }
    return halves;
  }

  static List<RgbPlane> _alignBand(_BandAlignInput input) => <RgbPlane>[
    for (int index = 0; index < input.sources.length; index++)
      ModelInputBuilder.toAlignedHalfBand(
        input.sources[index],
        transform: input.transforms[index],
        bandLeft: input.band.left,
        bandTop: input.band.top,
        bandWidth: input.band.width,
        bandHeight: input.band.height,
      ),
  ];

  /// 허용 끝까지 5프레임 간격 띠 전체 추론 > 정지 문턱 이상 봉우리 (축소 띠 px)
  static Future<List<HeatmapPeak>> _findCoarsePeaks(
    BallModelRuntime runtime,
    List<RgbPlane> halves,
    int lastPosition,
  ) async {
    final int width = halves.first.width, height = halves.first.height;
    final List<HeatmapPeak> peaks = <HeatmapPeak>[];
    for (
      int position = 1;
      position <= lastPosition;
      position += BallModelSettings.coarseFrameStride
    ) {
      final Float32List heatmap = await runtime.predictHeatmap(
        BallHeatmapModelKind.address,
        ModelInputBuilder.stackCrop(
          _neighborsOf(halves, position),
          left: 0,
          top: 0,
          width: width,
          height: height,
        ),
        height: height,
        width: width,
      );
      peaks.addAll(
        RestBallEventFinder.findFramePeaks(
          HeatmapPlane(width: width, height: height, values: heatmap),
          BallModelSettings.restThreshold,
        ),
      );
    }
    return peaks;
  }

  /// 크롭 하나를 창 전 프레임 추론 > 안쪽 상자 히트맵 목록 (창 순서)
  static Future<List<HeatmapPlane>> _inferCropFrames(
    BallModelRuntime runtime,
    List<RgbPlane> halves,
    ModelCrop crop,
  ) async {
    final List<HeatmapPlane> heatmaps = <HeatmapPlane>[];
    for (int position = 0; position < halves.length; position++) {
      final Float32List heatmap = await runtime.predictHeatmap(
        BallHeatmapModelKind.address,
        ModelInputBuilder.stackCrop(
          _neighborsOf(halves, position),
          left: crop.left,
          top: crop.top,
          width: crop.width,
          height: crop.height,
        ),
        height: crop.height,
        width: crop.width,
      );
      heatmaps.add(_innerPart(heatmap, crop));
    }
    return heatmaps;
  }

  /// 앞·자신·뒤 프레임 (창 양 끝은 이웃 대신 자신을 반복, 원본 run_window 와 같음)
  static List<RgbPlane> _neighborsOf(List<RgbPlane> halves, int position) =>
      <RgbPlane>[
        halves[math.max(0, position - 1)],
        halves[position],
        halves[math.min(halves.length - 1, position + 1)],
      ];

  static HeatmapPlane _innerPart(Float32List heatmap, ModelCrop crop) {
    final Float32List inner = Float32List(crop.innerWidth * crop.innerHeight);
    final int offsetX = crop.innerLeft - crop.left;
    final int offsetY = crop.innerTop - crop.top;
    for (int row = 0; row < crop.innerHeight; row++) {
      final int source = (row + offsetY) * crop.width + offsetX;
      inner.setRange(
        row * crop.innerWidth,
        (row + 1) * crop.innerWidth,
        heatmap,
        source,
      );
    }
    return HeatmapPlane(
      width: crop.innerWidth,
      height: crop.innerHeight,
      values: inner,
    );
  }
}
