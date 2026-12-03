import 'dart:math' as math;

import 'flight_motion_predictor.dart';
import 'flight_trace.dart';
import 'launch_track_linker.dart';
import 'moving_blob_detector.dart';

/// 추적 중 상태: 받아들인 점, 프레임별 기록, 연속 놓친 수, 예측 오차 평균(픽셀)
class FlightTrackingState {
  // 예측 오차 평균 갱신 비중 (새 오차)
  static const double residualUpdateWeight = 0.5;

  FlightTrackingState(List<LaunchTrackPoint> linkedTrack, this.frames)
    : acceptedPoints = List<LaunchTrackPoint>.of(linkedTrack);

  final List<LaunchTrackPoint> acceptedPoints;
  final List<TrackedFrame> frames;
  int missedFrameCount = 0;
  double residualAverage = 0;

  /// 찾은 물체를 다음 예측의 근거로 받아들이고 예측 오차·놓친 수 갱신
  void accept(MovingBlob blob, int frameIndex, FlightPrediction prediction) {
    final LaunchTrackPoint lastPoint = acceptedPoints.last;
    final double residual = measureDistance(
      blob.centerX,
      blob.centerY,
      prediction.x,
      prediction.y,
    );
    residualAverage =
        residualUpdateWeight * residual +
        (1 - residualUpdateWeight) * residualAverage;
    missedFrameCount = 0;
    acceptedPoints.add(
      LaunchTrackPoint(
        frameIndex: frameIndex,
        centerX: blob.centerX,
        centerY: blob.centerY,
        alongDistance:
            lastPoint.alongDistance +
            measureDistance(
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

  /// 두 점 사이 거리 (픽셀)
  static double measureDistance(
    double fromX,
    double fromY,
    double toX,
    double toY,
  ) => math.sqrt(math.pow(toX - fromX, 2) + math.pow(toY - fromY, 2));
}
