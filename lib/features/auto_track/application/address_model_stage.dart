import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/application/address_window_preparer.dart';
import 'package:ballpen_shot/features/auto_track/application/aligned_band_chunks.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_band_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_crop_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_change_gate.dart';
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

/// 크롭 하나의 창 전 프레임 히트맵 (안쪽 상자, 창 순서)과 원본 기준 좌표 원점
typedef AddressCropHeatmaps = ({
  List<HeatmapPlane> heatmaps,
  double originX,
  double originY,
});

/// 어드레스 모드 창 하나 (원본: m5_test_score.window_events): 준비된 창(-1.5s~+1.0s, 지면 보정) > 발밑 띠 1/2 정렬
/// > 거친 탐색(5프레임 간격 띠 전체, 정렬과 겹침) > 정지 공 주변 크롭 전 프레임 추론 > S3 소리 모드 최고 사건
abstract final class AddressModelStage {
  /// 준비된 창(프레임·지면 보정) > 정렬 띠 > 거친 탐색 > 크롭 추론 > S3 최고 사건 (없으면 null)
  static Future<AddressWindowEvent?> analyzeWindow(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required AddressWindowPlan plan,
    required double soundScore,
  }) async {
    final List<int> frames = plan.frames;
    final ({int first, int last}) allowed = plan.allowed;
    RestBallEvent? best;
    for (final AddressCropHeatmaps crop in await inferCropHeatmaps(
      reader,
      runtime,
      frames: frames,
      transforms: plan.transforms,
      lastCoarsePosition: math.min(
        frames.length - 2,
        allowed.last - frames.first,
      ),
    )) {
      final List<RestBallEvent> events = RestBallEventFinder.findEvents(
        heatmaps: crop.heatmaps,
        frameNumbers: frames,
        originX: crop.originX,
        originY: crop.originY,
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
      soundSeconds: plan.soundSeconds,
      soundScore: soundScore,
      frames: frames,
      transforms: plan.transforms,
    );
  }

  /// 프레임·지면 보정 > 정렬 띠 > 거친 탐색(1 ~ lastCoarsePosition) > 정지 공 후보 묶음마다 크롭 전 프레임 히트맵
  /// 크롭 안쪽 값은 띠 전체 추론과 같음 (원본 영역 전체 히트맵을 필요한 곳만 계산)
  /// isReuseAllowedAt(창 순번) 이 있으면 그 위치는 변화 감지 게이트로 직전 결과 재사용 가능 (#166)
  static Future<List<AddressCropHeatmaps>> inferCropHeatmaps(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required List<int> frames,
    required List<PlaneTransform> transforms,
    required int lastCoarsePosition,
    bool Function(int position)? isReuseAllowedAt,
  }) async {
    final PixelRegion band = AddressBandPlanner.bandOf(
      reader.sourceSize.width,
      reader.sourceSize.height,
    );
    final AlignedBandChunks chunks = AlignedBandChunks.start(
      reader,
      frames,
      transforms,
      band,
    );
    final List<HeatmapPeak> coarsePeaks = await _findCoarsePeaks(
      runtime,
      chunks,
      frames.length,
      lastCoarsePosition,
      isReuseAllowedAt,
    );
    final List<RgbPlane> halves = await chunks.all();
    final List<ModelCrop> crops = AddressCropPlanner.planCrops(
      coarsePeaks,
      bandWidth: halves.first.width,
      bandHeight: halves.first.height,
    );
    return <AddressCropHeatmaps>[
      for (final ModelCrop crop in crops)
        (
          heatmaps: await _inferCropFrames(
            runtime,
            halves,
            crop,
            isReuseAllowedAt,
          ),
          originX:
              (band.left + crop.innerLeft * BallModelSettings.addressDownscale)
                  .toDouble(),
          originY:
              (band.top + crop.innerTop * BallModelSettings.addressDownscale)
                  .toDouble(),
        ),
    ];
  }

  /// 정해진 크롭 하나만 (거친 탐색 없이) 창 전 프레임 히트맵: 크롭 중심 = 기준 좌표 원본 px 한 점
  static Future<AddressCropHeatmaps> inferSpotHeatmaps(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required List<int> frames,
    required List<PlaneTransform> transforms,
    required ({double x, double y}) spot,
    required int coreHalfModelPixels,
    bool Function(int position)? isReuseAllowedAt,
  }) async {
    final PixelRegion band = AddressBandPlanner.bandOf(
      reader.sourceSize.width,
      reader.sourceSize.height,
    );
    final List<RgbPlane> halves = await AlignedBandChunks.start(
      reader,
      frames,
      transforms,
      band,
    ).all();
    const int scale = BallModelSettings.addressDownscale;
    final ModelCrop crop = AddressCropPlanner.planSpotCrop(
      x: (spot.x - band.left) / scale,
      y: (spot.y - band.top) / scale,
      coreHalfModelPixels: coreHalfModelPixels,
      bandWidth: halves.first.width,
      bandHeight: halves.first.height,
    );
    return (
      heatmaps: await _inferCropFrames(runtime, halves, crop, isReuseAllowedAt),
      originX: (band.left + crop.innerLeft * scale).toDouble(),
      originY: (band.top + crop.innerTop * scale).toDouble(),
    );
  }

  /// 허용 끝까지 5프레임 간격 띠 전체 추론 > 정지 문턱 이상 봉우리 (축소 띠 px)
  /// 필요한 묶음만 기다려 남은 묶음 정렬과 겹침, 게이트 허용 위치는 직전과 거의 같으면 직전 결과
  static Future<List<HeatmapPeak>> _findCoarsePeaks(
    BallModelRuntime runtime,
    AlignedBandChunks chunks,
    int frameCount,
    int lastPosition,
    bool Function(int position)? isReuseAllowedAt,
  ) async {
    final ModelInputChangeGate gate = ModelInputChangeGate();
    final List<HeatmapPeak> peaks = <HeatmapPeak>[];
    for (
      int position = 1;
      position <= lastPosition;
      position += BallModelSettings.coarseFrameStride
    ) {
      final List<RgbPlane> neighbors = <RgbPlane>[
        for (final int neighbor in _neighborPositionsOf(position, frameCount))
          await chunks.halfAt(neighbor),
      ];
      final int width = neighbors.first.width, height = neighbors.first.height;
      final Float32List input = ModelInputBuilder.stackCrop(
        neighbors,
        left: 0,
        top: 0,
        width: width,
        height: height,
      );
      final Float32List heatmap = await gate.infer(
        input,
        isReuseAllowed: isReuseAllowedAt?.call(position) ?? false,
        predict: () => runtime.predictHeatmap(
          BallHeatmapModelKind.address,
          input,
          height: height,
          width: width,
        ),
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

  /// 크롭 하나를 창 전 프레임 추론 > 안쪽 상자 히트맵 목록 (창 순서, 게이트 허용 위치는 직전과 거의 같으면 직전 결과)
  static Future<List<HeatmapPlane>> _inferCropFrames(
    BallModelRuntime runtime,
    List<RgbPlane> halves,
    ModelCrop crop,
    bool Function(int position)? isReuseAllowedAt,
  ) async {
    final ModelInputChangeGate gate = ModelInputChangeGate();
    final List<HeatmapPlane> heatmaps = <HeatmapPlane>[];
    for (int position = 0; position < halves.length; position++) {
      final Float32List input = ModelInputBuilder.stackCrop(
        _neighborsOf(halves, position),
        left: crop.left,
        top: crop.top,
        width: crop.width,
        height: crop.height,
      );
      final Float32List heatmap = await gate.infer(
        input,
        isReuseAllowed: isReuseAllowedAt?.call(position) ?? false,
        predict: () => runtime.predictHeatmap(
          BallHeatmapModelKind.address,
          input,
          height: crop.height,
          width: crop.width,
        ),
      );
      heatmaps.add(_innerPart(heatmap, crop));
    }
    return heatmaps;
  }

  /// 앞·자신·뒤 프레임 (창 양 끝은 이웃 대신 자신을 반복, 원본 run_window 와 같음)
  static List<RgbPlane> _neighborsOf(
    List<RgbPlane> halves,
    int position,
  ) => <RgbPlane>[
    for (final int neighbor in _neighborPositionsOf(position, halves.length))
      halves[neighbor],
  ];

  static List<int> _neighborPositionsOf(int position, int frameCount) => <int>[
    math.max(0, position - 1),
    position,
    math.min(frameCount - 1, position + 1),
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
