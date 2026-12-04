import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_persist_judge.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_event_finder.dart';

/// 잔존 확인 (R 필수 조건): 이탈 뒤 1초 간격 표본마다 이탈 자리 주변 3프레임 > 어드레스 모델 > 같은 자리 정지 공
/// 남은 공이 확인되면 바로 멈춤, 영상 끝이나 20초까지 없으면 사라진 공
abstract final class BallPersistStage {
  static Future<bool> isBallRemaining(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required int departureFrame,
    required PixelPoint spot,
  }) async {
    final PixelRegion? region = _cropAround(reader, spot);
    if (region == null) return false;
    final double framesPerSecond = reader.videoInfo.framesPerSecond;
    final int sampleCount =
        BallModelSettings.persistSeconds ~/
        BallModelSettings.persistSampleSeconds;
    final List<PixelPoint?> nearestPeaks = <PixelPoint?>[];
    for (int sample = 1; sample <= sampleCount; sample++) {
      final int center =
          departureFrame +
          (sample * BallModelSettings.persistSampleSeconds * framesPerSecond)
              .round();
      if (center + 1 > reader.lastFrame) break;
      final List<HeatmapPeak> peaks = await _findPeaks(
        reader,
        runtime,
        region,
        center,
      );
      nearestPeaks.add(BallPersistJudge.findNearestPeak(peaks, spot));
      if (BallPersistJudge.isBallRemaining(nearestPeaks)) return true;
    }
    return false;
  }

  /// 자리 중심 정사각 영역 (원본 px, 한 변 16의 배수, 화면 안), 너무 작으면 null
  static PixelRegion? _cropAround(BallModelReader reader, PixelPoint spot) {
    const int unit = BallModelSettings.bandUnitPixels;
    const int half =
        BallModelSettings.persistCropHalfModelPixels *
        BallModelSettings.addressDownscale;
    final int left = math.max(0, spot.x.round() - half);
    final int top = math.max(0, spot.y.round() - half);
    final int width =
        (math.min(reader.sourceSize.width, spot.x.round() + half) - left) ~/
        unit *
        unit;
    final int height =
        (math.min(reader.sourceSize.height, spot.y.round() + half) - top) ~/
        unit *
        unit;
    if (width < unit * 2 || height < unit * 2) return null;
    return PixelRegion(left: left, top: top, width: width, height: height);
  }

  /// 표본 하나: 앞·자신·뒤 3프레임 영역 > 1/2 축소 > 추론 > 정지 문턱 이상 봉우리 (원본 px)
  static Future<List<HeatmapPeak>> _findPeaks(
    BallModelReader reader,
    BallModelRuntime runtime,
    PixelRegion region,
    int center,
  ) async {
    final List<RgbPlane> halves = <RgbPlane>[
      for (final RgbPlane source in await reader.readColorFrames(<int>[
        center - 1,
        center,
        center + 1,
      ], region))
        ModelInputBuilder.toAlignedHalfBand(
          source,
          transform: PlaneTransform.identity,
          bandLeft: region.left,
          bandTop: region.top,
          bandWidth: region.width,
          bandHeight: region.height,
        ),
    ];
    final int width = halves.first.width, height = halves.first.height;
    final Float32List heatmap = await runtime.predictHeatmap(
      BallHeatmapModelKind.address,
      ModelInputBuilder.stackCrop(
        halves,
        left: 0,
        top: 0,
        width: width,
        height: height,
      ),
      height: height,
      width: width,
    );
    const int scale = BallModelSettings.addressDownscale;
    return <HeatmapPeak>[
      for (final HeatmapPeak peak in RestBallEventFinder.findFramePeaks(
        HeatmapPlane(width: width, height: height, values: heatmap),
        BallModelSettings.restThreshold,
      ))
        HeatmapPeak(
          x: region.left + peak.x * scale,
          y: region.top + peak.y * scale,
          probability: peak.probability,
        ),
    ];
  }
}
