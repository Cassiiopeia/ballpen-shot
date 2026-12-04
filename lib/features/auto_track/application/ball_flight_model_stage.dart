import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_persist_judge.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_camera_registration.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/tiled_heatmap_canvas.dart';

/// 비행 묶음 입력·출력 (isolate 왕복): 정합 상태, 묶음 프레임 번호·원본 영역, 비행 상자·읽기 영역
typedef _FlightChunkInput = ({
  FlightCameraRegistration registration,
  List<int> frames,
  List<RgbPlane> sources,
  PixelRegion box,
  PixelRegion readArea,
});
typedef _FlightChunkOutput = ({
  FlightCameraRegistration registration,
  Map<int, PlaneTransform> transforms,
  List<RgbPlane> warped,
});

/// 비행 모델 추적 (원본: m5_flight_e2e.extract_event + track_event, 가중치 fv3, 설정 m5 기본 τ0.15·놓침 4)
/// 이탈 -3 ~ +76 프레임 원본 영역 > 이탈 -2 기준 먼 배경 정합 > 정렬 상자 > 타일 히트맵 > 비행 점 연쇄 > 화면 점
abstract final class BallFlightModelStage {
  // 읽기 영역에 더하는 카메라 이동 여유 (원본 px)
  static const int readMarginPixels = 32;
  // 추적 설정 (flight2 m12 로 바꿀 자리)
  static const BallFlightTrackerSettings trackerSettings =
      BallFlightTrackerSettings.m5Default;

  /// referenceRest: 이탈 -2 프레임 화면 좌표 정지 공 > 정규화 화면 점 (3점 미만이면 빈 목록)
  static Future<List<TimedScreenPoint>> track(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required int departureFrame,
    required PixelPoint referenceRest,
  }) async {
    final int first = departureFrame - BallModelSettings.flightPreFrames;
    final int last = math.min(
      reader.lastFrame,
      departureFrame + BallModelSettings.flightHorizonFrames + 1,
    );
    final PixelRegion? box = _flightBox(reader, referenceRest);
    if (first < 0 || box == null) return const <TimedScreenPoint>[];
    final _FlightFrameSource source = _FlightFrameSource(
      reader: reader,
      runtime: runtime,
      frames: <int>[for (int frame = first; frame <= last; frame++) frame],
      box: box,
      referenceFrame: departureFrame + BallModelSettings.flightReferenceOffset,
    );
    final List<FlightChainPoint> chain = await BallFlightTracker.track(
      source,
      restX: referenceRest.x - box.left,
      restY: referenceRest.y - box.top,
      impactFrame: departureFrame,
      lastFrame: departureFrame + BallModelSettings.flightHorizonFrames,
      settings: trackerSettings,
    );
    return <TimedScreenPoint>[
      for (final FlightChainPoint point in chain)
        source.toScreenPoint(point.frame, point.x, point.y),
    ];
  }

  /// 정지 공 기준 비행 영역 (원본 int 자름, 화면 안, 크기 8의 배수), 비면 null
  static PixelRegion? _flightBox(BallModelReader reader, PixelPoint rest) {
    const int unit = BallModelSettings.modelStridePixels;
    final int left = math.max(
      0,
      (rest.x + BallModelSettings.flightRegionLeft).toInt(),
    );
    final int top = math.max(
      0,
      (rest.y + BallModelSettings.flightRegionTop).toInt(),
    );
    final int right = math.min(
      reader.sourceSize.width,
      (rest.x + BallModelSettings.flightRegionRight).toInt(),
    );
    final int bottom = math.min(
      reader.sourceSize.height,
      (rest.y + BallModelSettings.flightRegionBottom).toInt(),
    );
    final int width = (right - left) ~/ unit * unit;
    final int height = (bottom - top) ~/ unit * unit;
    if (width <= 0 || height <= 0) return null;
    return PixelRegion(left: left, top: top, width: width, height: height);
  }

  /// 별도 isolate: 묶음 밝기 정합 > 프레임 변환(기준 화면 > 그 화면) > 정렬 상자 RGB
  static _FlightChunkOutput _registerAndWarp(_FlightChunkInput input) {
    for (int index = 0; index < input.frames.length; index++) {
      input.registration.add(
        input.frames[index],
        _brightnessOf(input.sources[index]),
      );
    }
    final PixelRegion read = input.readArea;
    final PlaneTransform toRegion = PlaneTransform.translation(
      -read.left.toDouble(),
      -read.top.toDouble(),
    );
    final PlaneTransform fromRegion = PlaneTransform.translation(
      read.left.toDouble(),
      read.top.toDouble(),
    );
    final Map<int, PlaneTransform> transforms = <int, PlaneTransform>{
      for (final int frame in input.frames)
        frame: fromRegion
            .after(input.registration.transforms[frame]!)
            .after(toRegion),
    };
    return (
      registration: input.registration,
      transforms: transforms,
      warped: <RgbPlane>[
        for (int index = 0; index < input.frames.length; index++)
          ModelInputBuilder.warpBox(
            input.sources[index],
            transforms[input.frames[index]]!,
            boxLeft: input.box.left,
            boxTop: input.box.top,
            width: input.box.width,
            height: input.box.height,
          ),
      ],
    );
  }

  /// RGB > 밝기(RGB 최댓값, 정합 입력)
  static GrayFrame _brightnessOf(RgbPlane plane) {
    final Uint8List brightness = Uint8List(plane.width * plane.height);
    for (int index = 0; index < brightness.length; index++) {
      final int red = plane.rgb[index * 3], green = plane.rgb[index * 3 + 1];
      final int blue = plane.rgb[index * 3 + 2];
      final int warmer = red > green ? red : green;
      brightness[index] = warmer > blue ? warmer : blue;
    }
    return GrayFrame(
      width: plane.width,
      height: plane.height,
      pixels: brightness,
      timeSeconds: 0,
    );
  }
}

/// 비행 봉우리 공급: 프레임을 필요할 때 차례로 읽어 정렬, 타일 히트맵 캔버스, 앞으로 연장이 지나간 프레임 정리
class _FlightFrameSource implements FlightPeakSource {
  _FlightFrameSource({
    required this.reader,
    required this.runtime,
    required this.frames,
    required this.box,
    required int referenceFrame,
  }) : _registration = FlightCameraRegistration(referenceFrame),
       _readArea = _expand(box, reader) {
    _canvas = TiledHeatmapCanvas(
      regionWidth: box.width,
      regionHeight: box.height,
      frameNumbers: frames,
      inferBox: _inferBox,
    );
  }

  final BallModelReader reader;
  final BallModelRuntime runtime;
  final List<int> frames;
  final PixelRegion box;
  final PixelRegion _readArea;
  late final TiledHeatmapCanvas _canvas;
  FlightCameraRegistration _registration;
  final Map<int, RgbPlane> _warpedByFrame = <int, RgbPlane>{};
  final Map<int, PlaneTransform> _transformByFrame = <int, PlaneTransform>{};
  int _nextReadPosition = 0;

  @override
  Future<List<HeatmapPeak>?> findPeaksInBox(
    int frame,
    double left,
    double top,
    double right,
    double bottom,
  ) => _canvas.findPeaksInBox(frame, left, top, right, bottom);

  /// 캔버스 타일 정리 + 정렬 프레임 정리 (추론에 앞뒤 1장이 필요해 한 장씩 더 남김)
  @override
  void onForwardFrameReached(int frame, {required int keepThroughFrame}) {
    _canvas.onForwardFrameReached(frame, keepThroughFrame: keepThroughFrame);
    _warpedByFrame.removeWhere(
      (int storedFrame, RgbPlane _) =>
          storedFrame < frame - 2 && storedFrame > keepThroughFrame + 1,
    );
  }

  /// 상자 좌표 비행 점 > 그 프레임 화면 정규화 점
  TimedScreenPoint toScreenPoint(int frame, double x, double y) {
    final ({double x, double y}) framePoint = _transformByFrame[frame]!.apply(
      x + box.left,
      y + box.top,
    );
    return (
      timeSeconds: frame / reader.videoInfo.framesPerSecond,
      x: framePoint.x / reader.sourceSize.width,
      y: framePoint.y / reader.sourceSize.height,
    );
  }

  /// 앞·자신·뒤 정렬 프레임의 상자 > 비행 모델 히트맵
  Future<Float32List> _inferBox(
    int frame,
    int top,
    int left,
    int height,
    int width,
  ) async {
    await _readThrough(frame + 1);
    return runtime.predictHeatmap(
      BallHeatmapModelKind.flight,
      ModelInputBuilder.stackCrop(
        <RgbPlane>[
          _warpedByFrame[frame - 1]!,
          _warpedByFrame[frame]!,
          _warpedByFrame[frame + 1]!,
        ],
        left: left,
        top: top,
        width: width,
        height: height,
      ),
      height: height,
      width: width,
    );
  }

  /// frame 까지 아직 안 읽은 프레임을 묶음 단위로 읽어 정합·정렬 (별도 isolate)
  Future<void> _readThrough(int frame) async {
    while (_nextReadPosition < frames.length &&
        frames[_nextReadPosition] <= frame) {
      final List<int> chunk = frames.sublist(
        _nextReadPosition,
        math.min(
          _nextReadPosition + BallModelReader.colorChunkFrames,
          frames.length,
        ),
      );
      final _FlightChunkOutput output =
          await compute(BallFlightModelStage._registerAndWarp, (
            registration: _registration,
            frames: chunk,
            sources: await reader.readColorFrames(chunk, _readArea),
            box: box,
            readArea: _readArea,
          ));
      _registration = output.registration;
      _transformByFrame.addAll(output.transforms);
      for (int index = 0; index < chunk.length; index++) {
        _warpedByFrame[chunk[index]] = output.warped[index];
      }
      _nextReadPosition += chunk.length;
    }
  }

  static PixelRegion _expand(PixelRegion box, BallModelReader reader) {
    const int margin = BallFlightModelStage.readMarginPixels;
    final int left = math.max(0, box.left - margin);
    final int top = math.max(0, box.top - margin);
    return PixelRegion(
      left: left,
      top: top,
      width:
          math.min(reader.sourceSize.width, box.left + box.width + margin) -
          left,
      height:
          math.min(reader.sourceSize.height, box.top + box.height + margin) -
          top,
    );
  }
}
