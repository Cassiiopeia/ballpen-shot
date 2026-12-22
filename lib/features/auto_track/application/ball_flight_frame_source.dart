import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_feature_registration.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_heatmap_tile_cache.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/tiled_heatmap_canvas.dart';

/// 비행 묶음 입력·출력 (isolate 왕복): 정합 상태, 묶음 프레임 번호·원본 영역, 비행 상자·읽기 영역
typedef _FlightChunkInput = ({
  FlightFeatureRegistration registration,
  List<int> frames,
  List<RgbPlane> sources,
  PixelRegion box,
  PixelRegion readArea,
});
typedef _FlightChunkOutput = ({
  FlightFeatureRegistration registration,
  List<int> frames,
  Map<int, PlaneTransform> transforms,
  List<RgbPlane> warped,
});

/// 비행 봉우리 공급: 프레임을 필요할 때 차례로 읽어 정렬(다음 묶음은 미리), 타일 히트맵 캔버스, 앞으로 연장이 지나간 프레임 정리
class BallFlightFrameSource implements FlightPeakSource {
  BallFlightFrameSource({
    required this.reader,
    required this.runtime,
    required this.frames,
    required this.box,
    required int referenceFrame,
    FlightHeatmapTileCache? tileCache,
  }) : _registration = FlightFeatureRegistration(referenceFrame),
       _readArea = _expand(box, reader) {
    _canvas = TiledHeatmapCanvas(
      regionWidth: box.width,
      regionHeight: box.height,
      frameNumbers: frames,
      inferBox: _inferBox,
      tileCache: tileCache,
      onInferenceReused: (int frame) => _readThrough(frame + 1),
    );
  }

  // 읽기 영역에 더하는 카메라 이동 여유 (원본 px)
  static const int readMarginPixels = 32;
  // 묶음을 읽을 때 소스에 미리 알리는 뒤 프레임 수 (추적이 일찍 끝나면 이만큼까지 헛읽음)
  static const int planAheadFrames = 12;

  final BallModelReader reader;
  final BallModelRuntime runtime;
  final List<int> frames;
  final PixelRegion box;
  final PixelRegion _readArea;
  late final TiledHeatmapCanvas _canvas;
  FlightFeatureRegistration _registration;
  final Map<int, RgbPlane> _warpedByFrame = <int, RgbPlane>{};
  final Map<int, PlaneTransform> _transformByFrame = <int, PlaneTransform>{};
  int _nextReadPosition = 0;
  // 미리 시작한 다음 묶음 (_nextReadPosition 부터)
  Future<_FlightChunkOutput>? _prefetchedChunk;

  int get inferenceCallCount => _canvas.inferenceCallCount;
  int get reusedInferenceCount => _canvas.reusedInferenceCount;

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

  /// 상자 좌표 비행 점 > 그 프레임 원본 화소 좌표
  ({double x, double y}) toFramePixel(int frame, double x, double y) =>
      _transformByFrame[frame]!.apply(x + box.left, y + box.top);

  /// 상자 좌표 비행 점 > 그 프레임 화면 정규화 점
  TimedScreenPoint toScreenPoint(int frame, double x, double y) {
    final ({double x, double y}) framePoint = toFramePixel(frame, x, y);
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
    // 직전 봉우리 계산과 입력 만들기가 한 덩어리로 화면을 막지 않게 차례 넘기기 (#661)
    await Future<void>.delayed(Duration.zero);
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
  /// 끝나면 등급이 허용할 때 다음 묶음을 미리 시작 (추론과 겹침, 정합 상태는 묶음 순서대로 넘겨 결과 같음)
  Future<void> _readThrough(int frame) async {
    while (_nextReadPosition < frames.length &&
        frames[_nextReadPosition] <= frame) {
      final _FlightChunkOutput output =
          await (_prefetchedChunk ?? _prepareChunk(_nextReadPosition));
      _prefetchedChunk = null;
      _registration = output.registration;
      _transformByFrame.addAll(output.transforms);
      for (final (int index, int chunkFrame) in output.frames.indexed) {
        _warpedByFrame[chunkFrame] = output.warped[index];
      }
      _nextReadPosition += output.frames.length;
    }
    // 미리읽기 묶음 수는 메모리 예산 등급 (#223, 0 이면 필요할 때만 읽음, 정합 순서는 같아 결과 같음)
    final bool shouldPrefetch =
        reader.run.memoryBudgetSettings.flightPrefetchChunkCount > 0;
    if (shouldPrefetch &&
        _prefetchedChunk == null &&
        _nextReadPosition < frames.length) {
      final Future<_FlightChunkOutput> prefetched = _prepareChunk(
        _nextReadPosition,
      );
      // 추적이 먼저 끝나 기다리지 않는 묶음의 실패는 버림 (기다리면 그대로 전달)
      unawaited(prefetched.then<void>((_) {}, onError: (Object _) {}));
      _prefetchedChunk = prefetched;
    }
  }

  /// position 부터 묶음 읽기(뒤 프레임 예고) > 별도 isolate 정합·정렬 (정합 상태는 직전 묶음 결과)
  Future<_FlightChunkOutput> _prepareChunk(int position) async {
    final List<int> chunk = frames.sublist(
      position,
      math.min(position + BallModelReader.colorChunkFrames, frames.length),
    );
    reader.planColorFrames(
      frames.sublist(
        position,
        math.min(position + planAheadFrames, frames.length),
      ),
    );
    return tracedCompute(_registerAndWarp, (
      registration: _registration,
      frames: chunk,
      sources: await reader.readColorFrames(chunk, _readArea),
      box: box,
      readArea: _readArea,
    ), workName: 'flightAlign');
  }

  static PixelRegion _expand(PixelRegion box, BallModelReader reader) {
    const int margin = readMarginPixels;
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

  /// 별도 isolate: 묶음 휘도 정합 > 프레임 변환(기준 화면 > 그 화면) > 정렬 상자 RGB
  static _FlightChunkOutput _registerAndWarp(_FlightChunkInput input) {
    for (int index = 0; index < input.frames.length; index++) {
      input.registration.add(
        input.frames[index],
        _luminanceOf(input.sources[index]),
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
      frames: input.frames,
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

  /// RGB > 회색 휘도 (정합 입력, OpenCV RGB2GRAY 고정소수점 가중치 0.299·0.587·0.114)
  static GrayFrame _luminanceOf(RgbPlane plane) {
    final Uint8List luminance = Uint8List(plane.width * plane.height);
    for (int index = 0; index < luminance.length; index++) {
      final int red = plane.rgb[index * 3], green = plane.rgb[index * 3 + 1];
      final int blue = plane.rgb[index * 3 + 2];
      luminance[index] = (red * 4899 + green * 9617 + blue * 1868 + 8192) >> 14;
    }
    return GrayFrame(
      width: plane.width,
      height: plane.height,
      pixels: luminance,
      timeSeconds: 0,
    );
  }
}
