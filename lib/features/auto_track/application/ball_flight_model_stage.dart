import 'dart:math' as math;

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_flight_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_plausibility_check.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_sharp_turn_check.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_chain_summary.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_chain_tail_trimmer.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_heatmap_tile_cache.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_continuation_tail_trimmer.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';

/// 비행 추적 결과: 정규화 화면 점 (연쇄 전체), 연쇄 요약 (판정 우선순위·후보 필터)
typedef BallFlightTrack = ({
  List<TimedScreenPoint> screenPoints,
  FlightChainSummary summary,
  bool isTailDroppedAfterGap,
});

// 연쇄 1회 추적 산출: 좌표 변환을 가진 프레임 공급, 정리한 연쇄, 요약
typedef _TrackedChain = ({
  BallFlightFrameSource source,
  List<FlightChainPoint> chain,
  FlightChainSummary summary,
  bool isTailDroppedAfterGap,
});

/// 비행 모델 추적 (원본: m5_flight_e2e.extract_event + track_event, 가중치 fv3, 동결 설정 m12 τ0.15·놓침 8, 타일 160)
/// 이탈 -3 ~ +76 프레임 원본 영역 > 이탈 -2 기준 코너 광류 정합 (flightlib) > 정렬 상자 > 타일 히트맵 > 비행 점 연쇄 > 끝 정리 > 화면 점
/// 76 프레임까지 살아 있는 연쇄는 +180 까지 이어 감 (#233, 프레임은 필요할 때만 읽고 추론)
/// 약한 연쇄가 높이 솟으면 허용 반경을 넓혀 한 번 더 잇고, 그래도 약하면 화면 점을 비움: 확정 타구면 긴 규칙 경로 점만 대체 (판정은 그대로, #430)
/// 공일 수 없는 움직임(솟자마자 낙하, 낮고 느린 가로 이동)도 화면 점만 정리 (#668)
/// 급꺾임 연쇄는 화면 점만 정리: 클럽 머리 원호는 비움(확정 타구면 규칙 경로 점으로 대체), 뒤쪽 급꺾임은 그 앞까지 (판정은 그대로, #233)
abstract final class BallFlightModelStage {
  static const BallFlightTrackerSettings trackerSettings =
      BallFlightTrackerSettings.m5Frozen;

  static const BallFlightTrack noFlight = (
    screenPoints: <TimedScreenPoint>[],
    summary: FlightChainSummary.empty,
    isTailDroppedAfterGap: false,
  );

  /// referenceRest: 이탈 -2 프레임 화면 좌표 정지 공 > 화면 점 + 연쇄 요약
  static Future<BallFlightTrack> track(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required int departureFrame,
    required ({double x, double y}) referenceRest,
  }) async {
    final int first = departureFrame - BallModelSettings.flightPreFrames;
    final int last = math.min(
      reader.lastFrame,
      departureFrame + BallModelSettings.flightContinuationHorizonFrames + 1,
    );
    final PixelRegion? box = _flightBox(reader, referenceRest);
    if (first < 0 || box == null) return noFlight;
    // 첫 추적과 다시 잇기는 프레임·비행 상자·기준 프레임이 같아 타일을 나눠 씀 (#530)
    final FlightHeatmapTileCache tileCache = FlightHeatmapTileCache();
    Future<_TrackedChain> trackWith(
      BallFlightTrackerSettings settings, {
      int impactLeadFrames = 0,
    }) => _trackChain(
      BallFlightFrameSource(
        reader: reader,
        runtime: runtime,
        frames: <int>[for (int frame = first; frame <= last; frame++) frame],
        box: box,
        referenceFrame:
            departureFrame + BallModelSettings.flightReferenceOffset,
        tileCache: tileCache,
      ),
      settings: settings,
      restX: referenceRest.x - box.left,
      restY: referenceRest.y - box.top,
      departureFrame: departureFrame,
      impactFrame: departureFrame - impactLeadFrames,
    );
    final _TrackedChain tracked = await _preferRescued(
      await trackWith(trackerSettings),
      () => trackWith(
        BallFlightTrackerSettings.gapRescue,
        impactLeadFrames: BallModelSettings.rescueImpactLeadFrames,
      ),
      departureFrame: departureFrame,
    );
    final (
      :BallFlightFrameSource source,
      :List<FlightChainPoint> chain,
      :FlightChainSummary summary,
      :bool isTailDroppedAfterGap,
    ) = tracked;
    final bool isWeakHighRise = summary.isWeakHighRise(
      reader.sourceSize.height,
    );
    if (isWeakHighRise) {
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'flight chain : departure=$departureFrame'
        ' weak high rise (points=${summary.pointCount}'
        ' meanPeak=${summary.meanPeak} rise=${summary.risePixels})'
        ' > screen points dropped',
      );
    }
    return (
      screenPoints: <TimedScreenPoint>[
        for (final FlightChainPoint point in chain.take(
          isWeakHighRise
              ? 0
              : _countPlausiblePoints(
                  source,
                  chain.sublist(
                    0,
                    _countScreenPoints(source, chain, departureFrame),
                  ),
                  departureFrame,
                ),
        ))
          source.toScreenPoint(point.frame, point.x, point.y),
      ],
      summary: summary,
      isTailDroppedAfterGap: isTailDroppedAfterGap,
    );
  }

  /// 약한 연쇄만 다시 잇기 (이탈을 늦게 잡은 몫까지 앞에서부터) > 후보 기준 점 수를 채울 때만 채택 (강한 연쇄 결과는 그대로)
  static Future<_TrackedChain> _preferRescued(
    _TrackedChain tracked,
    Future<_TrackedChain> Function() rescue, {
    required int departureFrame,
  }) async {
    if (!tracked.summary.isWeak) return tracked;
    final _TrackedChain rescued = await rescue();
    _logRescueAttempt(rescued, departureFrame);
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'flight chain : departure=$departureFrame'
      ' inference first=${tracked.source.inferenceCallCount}'
      ' rescue=${rescued.source.inferenceCallCount}'
      ' reused=${rescued.source.reusedInferenceCount}',
    );
    if (rescued.summary.pointCount <
        BallModelSettings.candidateMinimumFlightPoints) {
      return tracked;
    }
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'flight chain : departure=$departureFrame'
      ' gap rescued ${tracked.summary.pointCount}'
      ' -> ${rescued.summary.pointCount} points',
    );
    return rescued;
  }

  /// 다시 잇기 결과 (채택 못 해도 남김): 점마다 프레임:x,y/확률
  static void _logRescueAttempt(_TrackedChain rescued, int departureFrame) {
    final String points = rescued.chain
        .map((FlightChainPoint point) {
          final pixel = rescued.source.toFramePixel(
            point.frame,
            point.x,
            point.y,
          );
          return '${point.frame}:${pixel.x.round()},${pixel.y.round()}'
              '/${point.probability.toStringAsFixed(2)}';
        })
        .join(' ');
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'flight chain : departure=$departureFrame gap rescue tried [$points]',
    );
  }

  /// 연쇄 추적 > 놓친 끝 정리 > 요약
  static Future<_TrackedChain> _trackChain(
    BallFlightFrameSource source, {
    required BallFlightTrackerSettings settings,
    required double restX,
    required double restY,
    required int departureFrame,
    required int impactFrame,
  }) async {
    final List<FlightChainPoint> trackedChain = await BallFlightTracker.track(
      source,
      restX: restX,
      restY: restY,
      impactFrame: impactFrame,
      lastFrame: departureFrame + BallModelSettings.flightHorizonFrames,
      settings: settings,
      continueThroughFrame:
          departureFrame + BallModelSettings.flightContinuationHorizonFrames,
    );
    // 원본 추적기는 동결 이식이라 그대로 두고, 공을 놓친 뒤 끌려간 끝만 여기서 버림 (#226)
    // 이어 간 하강은 놓친 끝도 버림 (#233)
    final List<FlightChainPoint> chain = FlightContinuationTailTrimmer.trim(
      FlightChainTailTrimmer.trim(trackedChain),
      fromFrame: departureFrame + BallModelSettings.flightHorizonFrames,
      framePixelOf: (FlightChainPoint point) =>
          source.toFramePixel(point.frame, point.x, point.y),
    );
    if (chain.length < trackedChain.length) {
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'flight chain : departure=$departureFrame'
        ' tail trimmed ${trackedChain.length} -> ${chain.length}'
        ' (unreachable from recent velocity or lost after continuation)',
      );
    }
    return (
      source: source,
      chain: chain,
      summary: _summarize(source, chain, departureFrame),
      isTailDroppedAfterGap: FlightChainTailTrimmer.isCutAfterGap(trackedChain),
    );
  }

  /// 연쇄 요약: 판정·후보 필터는 원본 추적 범위 점만 (이어 간 하강 점이 봉우리 평균을 바꾸지 않게)
  static FlightChainSummary _summarize(
    BallFlightFrameSource source,
    List<FlightChainPoint> chain,
    int departureFrame,
  ) => FlightChainSummary.of(<({double y, double probability})>[
    for (final FlightChainPoint point in chain)
      if (point.frame <= departureFrame + BallModelSettings.flightHorizonFrames)
        (
          y: source.toFramePixel(point.frame, point.x, point.y).y,
          probability: point.probability,
        ),
  ]);

  /// 급꺾임 검사 > 화면에 그릴 앞쪽 점 수 (초반 = 클럽 머리 원호 > 0, 뒤쪽 = 꺾인 점까지), 판정 요약은 그대로
  static int _countScreenPoints(
    BallFlightFrameSource source,
    List<FlightChainPoint> chain,
    int departureFrame,
  ) {
    final List<FramePixelPoint> chainPixels = <FramePixelPoint>[
      for (final FlightChainPoint point in chain)
        _toFramePixelPoint(source, point),
    ];
    final bool isClubHeadArc = FlightSharpTurnCheck.isClubHeadArc(chainPixels);
    final int screenPointCount = isClubHeadArc
        ? 0
        : FlightSharpTurnCheck.countPointsBeforeSharpTurn(chainPixels);
    if (isClubHeadArc) {
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'flight chain : departure=$departureFrame'
        ' club head arc (fast early turn) > screen points dropped',
      );
    } else if (screenPointCount < chain.length) {
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'flight chain : departure=$departureFrame'
        ' sharp turn > screen points ${chain.length} -> $screenPointCount',
      );
    }
    return screenPointCount;
  }

  /// 공일 수 없는 움직임 > 화면에 그릴 앞쪽 점 수 (상자 좌표 = 카메라 흔들림을 맞춘 좌표), 판정 요약은 그대로
  static int _countPlausiblePoints(
    BallFlightFrameSource source,
    List<FlightChainPoint> chain,
    int departureFrame,
  ) {
    final int plausibleCount = FlightPlausibilityCheck.countPlausiblePoints(
      <FramePixelPoint>[
        for (final FlightChainPoint point in chain)
          (frame: point.frame, x: point.x, y: point.y),
      ],
      framesPerSecond: source.reader.videoInfo.framesPerSecond,
      shortSidePixels: math.min(
        source.reader.sourceSize.width,
        source.reader.sourceSize.height,
      ),
    );
    if (plausibleCount < chain.length) {
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'flight chain : departure=$departureFrame'
        ' implausible motion > screen points ${chain.length}'
        ' -> $plausibleCount',
      );
    }
    return plausibleCount;
  }

  static FramePixelPoint _toFramePixelPoint(
    BallFlightFrameSource source,
    FlightChainPoint point,
  ) {
    final ({double x, double y}) pixel = source.toFramePixel(
      point.frame,
      point.x,
      point.y,
    );
    return (frame: point.frame, x: pixel.x, y: pixel.y);
  }

  /// 정지 공 기준 비행 영역 (원본 int 자름, 화면 안, 크기 8의 배수), 비면 null
  static PixelRegion? _flightBox(
    BallModelReader reader,
    ({double x, double y}) rest,
  ) {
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
}
