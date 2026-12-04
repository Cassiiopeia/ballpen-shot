import 'dart:math' as math;

import 'ball_model_settings.dart';
import 'heatmap_plane.dart';

/// 화면 위 한 점 (원본 px)
typedef PixelPoint = ({double x, double y});

/// 잔존 확인 근사 (원본: m5_common.is_rest_ball_remaining, 이탈 뒤 20초 안에 30px 안 정지 공이 생기면 남은 공)
/// 영상 전체 정지 공 대신 1초 간격 표본: 이탈 자리 30px 안 봉우리가 연속 2표본 같은 자리(4px)에 있으면 남은 공
abstract final class BallPersistJudge {
  /// 봉우리(원본 px) 중 자리에서 30px 안 가장 가까운 것 (없으면 null)
  static PixelPoint? findNearestPeak(List<HeatmapPeak> peaks, PixelPoint spot) {
    PixelPoint? nearest;
    double nearestDistance = BallModelSettings.persistPixels;
    for (final HeatmapPeak peak in peaks) {
      final double distance = _distance((x: peak.x, y: peak.y), spot);
      if (distance <= nearestDistance) {
        nearest = (x: peak.x, y: peak.y);
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  /// 표본 순서대로 가장 가까운 봉우리 > 연속 표본이 같은 자리면 남은 공
  static bool isBallRemaining(List<PixelPoint?> nearestPeaks) {
    int stillCount = 0;
    PixelPoint? previous;
    for (final PixelPoint? current in nearestPeaks) {
      if (current == null) {
        stillCount = 0;
      } else if (previous != null &&
          _distance(previous, current) <=
              BallModelSettings.persistStillPixels) {
        stillCount++;
      } else {
        stillCount = 1;
      }
      if (stillCount >= BallModelSettings.persistConsecutiveSamples) {
        return true;
      }
      previous = current;
    }
    return false;
  }

  static double _distance(PixelPoint first, PixelPoint second) => math.sqrt(
    math.pow(first.x - second.x, 2) + math.pow(first.y - second.y, 2),
  );
}
