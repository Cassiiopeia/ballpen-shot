import 'dart:math' as math;

import 'analysis_settings.dart';
import 'flight_motion_predictor.dart';
import 'flight_trace.dart';
import 'gray_frame.dart';
import 'impact_candidate.dart';
import 'launch_track_linker.dart';
import 'moving_blob_detector.dart';
import 'window_ball_finder.dart';

/// 화면 비율 좌표 변환: 프레임 중심 좌표(픽셀) > 흔들림 보정을 되돌린 화면 비율 좌표와 시각
typedef ScreenPointConverter =
    TimedScreenPoint Function(double centerX, double centerY, int frameIndex);

/// 공 끝까지 추적: 발사 직후 연결 점 > 다음 프레임 위치 예측 > 예측 주변 창에서만 탐색 > 찾으면 갱신
/// 못 찾으면 예측으로 진행, 연속 실패가 한계(정점에 머무는 공은 더 김)를 넘거나 예측이 화면 밖이면 종료 (전체 프레임 탐색 없음)
abstract final class FlightTracker {
  // 이 점 수 미만이면 속도 변화를 읽을 수 없어 추적하지 않음
  static const int minimumLinkedPointCount =
      LaunchTrackLinker.minimumComparablePointCount;
  // 예측 창 반지름: 공 지름 배수 바닥값과 최소 픽셀, 직전 걸음 비율, 예측 오차 평균 배수, 놓친 프레임당 걸음 비율
  static const double windowDiameterMultiplier = 2.5;
  static const double minimumWindowRadiusPixels = 4;
  static const double windowStepRatio = 0.15;
  static const double windowResidualMultiplier = 3;
  static const double windowMissedStepRatio = 0.35;
  // 예측 창 상한 (짧은 변 대비 비율)
  static const double maximumWindowShortSideRatio = 0.15;
  // 예측 오차 평균 갱신 비중 (새 오차)
  static const double residualUpdateWeight = 0.5;
  // 화면 밖 판정 여유: 공 지름 배수
  static const double offscreenMarginDiameters = 2;
  // 연속 실패 종료 한계 (초)와 최소 프레임 수
  static const double maximumLostSeconds = 0.1;
  static const int minimumLostFrames = 3;
  // 정점에 머무는 공은 프레임 차분에 안 잡혀 더 오래 기다림 (초)
  static const double maximumApexLostSeconds = 0.25;
  // 공 지름 하한 (픽셀): 몇 픽셀짜리 점도 추적
  static const double minimumDiameterPixels = 3;

  /// 추적 안 하면 null (연결 점 부족). linkedTrack: 발사 직후 연결 점, noiseThreshold: 차분 문턱
  static FlightTrace? track({
    required List<GrayFrame> stableFrames,
    required List<LaunchTrackPoint> linkedTrack,
    required double noiseThreshold,
    required AnalysisSettings settings,
    required ScreenPointConverter toScreenPoint,
  }) {
    if (linkedTrack.length < minimumLinkedPointCount) return null;
    final _TrackingState state = _TrackingState(linkedTrack, <TrackedFrame>[
      for (final LaunchTrackPoint point in linkedTrack)
        _toLinkedFrame(point, toScreenPoint),
    ]);
    final int maximumLostFrames = math.max(
      minimumLostFrames,
      (maximumLostSeconds * settings.framesPerSecond).round(),
    );
    FlightTrackEndReason endReason = FlightTrackEndReason.videoEnd;
    // 다음 프레임이 있어야 3프레임 차분 가능
    for (
      int frameIndex = linkedTrack.last.frameIndex + 1;
      frameIndex <= stableFrames.length - 2;
      frameIndex++
    ) {
      final bool isInsideFrame = _tryAdvance(
        state: state,
        stableFrames: stableFrames,
        frameIndex: frameIndex,
        noiseThreshold: noiseThreshold,
        toScreenPoint: toScreenPoint,
      );
      if (!isInsideFrame) {
        endReason = FlightTrackEndReason.leftFrame;
        break;
      }
      final bool isStalled = FlightMotionPredictor.isStalledAtApex(
        FlightMotionPredictor.listRecentVelocities(state.acceptedPoints).last,
        _estimateDiameter(state.acceptedPoints.last),
      );
      if (state.missedFrameCount >
          (isStalled
              ? (maximumApexLostSeconds * settings.framesPerSecond).round()
              : maximumLostFrames)) {
        endReason = FlightTrackEndReason.lost;
        break;
      }
    }
    return FlightTrace(frames: state.frames, endReason: endReason);
  }

  /// 한 프레임 진행: 예측 > 창 탐색 > 찾으면 갱신, 못 찾으면 놓침 기록. 예측이 화면 밖이면 false
  static bool _tryAdvance({
    required _TrackingState state,
    required List<GrayFrame> stableFrames,
    required int frameIndex,
    required double noiseThreshold,
    required ScreenPointConverter toScreenPoint,
  }) {
    final int frameWidth = stableFrames.first.width;
    final int frameHeight = stableFrames.first.height;
    final FlightPrediction prediction = FlightMotionPredictor.predict(
      state.acceptedPoints,
      frameIndex,
    );
    final double diameter = _estimateDiameter(state.acceptedPoints.last);
    if (_isOutsideFrame(
      prediction,
      frameWidth,
      frameHeight,
      offscreenMarginDiameters * diameter,
    )) {
      return false;
    }
    final double windowRadius = math.min(
      _computeWindowRadius(
        diameter: diameter,
        stepPixels: prediction.stepPixels,
        residualAverage: state.residualAverage,
        missedFrameCount: state.missedFrameCount,
      ),
      maximumWindowShortSideRatio * math.min(frameWidth, frameHeight),
    );
    final MovingBlob? foundBlob = _findBestBlob(
      stableFrames: stableFrames,
      frameIndex: frameIndex,
      prediction: prediction,
      windowRadius: windowRadius,
      noiseThreshold: noiseThreshold,
      acceptedPoints: state.acceptedPoints,
    );
    final TimedScreenPoint predicted = toScreenPoint(
      prediction.x,
      prediction.y,
      frameIndex,
    );
    if (foundBlob == null) {
      state.missedFrameCount++;
    } else {
      state.accept(foundBlob, frameIndex, prediction);
    }
    state.frames.add(
      TrackedFrame(
        kind: foundBlob == null
            ? TrackedFrameKind.missed
            : TrackedFrameKind.found,
        frameIndex: frameIndex,
        position: foundBlob == null
            ? predicted
            : toScreenPoint(foundBlob.centerX, foundBlob.centerY, frameIndex),
        predictedX: predicted.x,
        predictedY: predicted.y,
        windowRadiusWidthFraction: windowRadius / frameWidth,
        areaPixels: foundBlob?.area ?? 0,
      ),
    );
    return true;
  }

  /// 예측 창 안 후보 중 예측에 가장 가까운 것 (면적이 직전보다 크게 늘지 않아야 함)
  static MovingBlob? _findBestBlob({
    required List<GrayFrame> stableFrames,
    required int frameIndex,
    required FlightPrediction prediction,
    required double windowRadius,
    required double noiseThreshold,
    required List<LaunchTrackPoint> acceptedPoints,
  }) {
    final LaunchTrackPoint lastPoint = acceptedPoints.last;
    final ({double x, double y}) lastVelocity =
        FlightMotionPredictor.listRecentVelocities(acceptedPoints).last;
    final int frameGap = frameIndex - lastPoint.frameIndex;
    final double diameter = _estimateDiameter(lastPoint);
    MovingBlob? bestBlob;
    double bestDistance = double.infinity;
    for (final MovingBlob blob in WindowBallFinder.find(
      frames: stableFrames,
      frameIndex: frameIndex,
      centerX: prediction.x,
      centerY: prediction.y,
      radius: windowRadius,
      threshold: noiseThreshold,
    )) {
      final double distance = _distance(
        blob.centerX,
        blob.centerY,
        prediction.x,
        prediction.y,
      );
      final bool isInsideWindow = distance <= windowRadius;
      final bool isNotGrowing =
          blob.area <=
          LaunchTrackLinker.maximumAreaGrowthRatio * lastPoint.area +
              LaunchTrackLinker.areaGrowthAllowance;
      final bool isMovingAlongHeading =
          FlightMotionPredictor.isMovingAlongHeading(
            step: (
              x: (blob.centerX - lastPoint.centerX) / frameGap,
              y: (blob.centerY - lastPoint.centerY) / frameGap,
            ),
            lastVelocity: lastVelocity,
            diameter: diameter,
          );
      if (isInsideWindow &&
          isNotGrowing &&
          isMovingAlongHeading &&
          distance < bestDistance) {
        bestDistance = distance;
        bestBlob = blob;
      }
    }
    return bestBlob;
  }

  static double _computeWindowRadius({
    required double diameter,
    required double stepPixels,
    required double residualAverage,
    required int missedFrameCount,
  }) =>
      math.max(minimumWindowRadiusPixels, windowDiameterMultiplier * diameter) +
      windowStepRatio * stepPixels +
      windowResidualMultiplier * residualAverage +
      windowMissedStepRatio * stepPixels * missedFrameCount;

  /// 물체 면적 > 지름 (하한 적용)
  static double _estimateDiameter(LaunchTrackPoint point) =>
      math.max(minimumDiameterPixels, 2 * math.sqrt(point.area / math.pi));

  static bool _isOutsideFrame(
    FlightPrediction prediction,
    int frameWidth,
    int frameHeight,
    double margin,
  ) =>
      prediction.x < -margin ||
      prediction.x > frameWidth + margin ||
      prediction.y < -margin ||
      prediction.y > frameHeight + margin;

  static TrackedFrame _toLinkedFrame(
    LaunchTrackPoint point,
    ScreenPointConverter toScreenPoint,
  ) {
    final TimedScreenPoint position = toScreenPoint(
      point.centerX,
      point.centerY,
      point.frameIndex,
    );
    return TrackedFrame(
      kind: TrackedFrameKind.linked,
      frameIndex: point.frameIndex,
      position: position,
      predictedX: position.x,
      predictedY: position.y,
      windowRadiusWidthFraction: 0,
      areaPixels: point.area,
    );
  }

  static double _distance(double fromX, double fromY, double toX, double toY) =>
      math.sqrt(math.pow(toX - fromX, 2) + math.pow(toY - fromY, 2));
}

/// 추적 중 상태: 받아들인 점, 프레임별 기록, 연속 놓친 수, 예측 오차 평균(픽셀)
class _TrackingState {
  _TrackingState(List<LaunchTrackPoint> linkedTrack, this.frames)
    : acceptedPoints = List<LaunchTrackPoint>.of(linkedTrack);

  final List<LaunchTrackPoint> acceptedPoints;
  final List<TrackedFrame> frames;
  int missedFrameCount = 0;
  double residualAverage = 0;

  /// 찾은 물체를 다음 예측의 근거로 받아들이고 예측 오차·놓친 수 갱신
  void accept(MovingBlob blob, int frameIndex, FlightPrediction prediction) {
    final LaunchTrackPoint lastPoint = acceptedPoints.last;
    final double residual = FlightTracker._distance(
      blob.centerX,
      blob.centerY,
      prediction.x,
      prediction.y,
    );
    residualAverage =
        FlightTracker.residualUpdateWeight * residual +
        (1 - FlightTracker.residualUpdateWeight) * residualAverage;
    missedFrameCount = 0;
    acceptedPoints.add(
      LaunchTrackPoint(
        frameIndex: frameIndex,
        centerX: blob.centerX,
        centerY: blob.centerY,
        alongDistance:
            lastPoint.alongDistance +
            FlightTracker._distance(
              blob.centerX,
              blob.centerY,
              lastPoint.centerX,
              lastPoint.centerY,
            ),
        sideDistance: 0,
        area: blob.area,
      ),
    );
  }
}
