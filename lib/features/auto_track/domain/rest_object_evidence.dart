import 'dart:math' as math;

import 'launch_track_linker.dart';
import 'rest_ball.dart';

/// 정지해 있던 물체가 공이었는지 보는 물리 근거 (공이 아니면 발사로 보지 않음)
/// 근거 1개: 떠난 물체의 첫 움직임 덩어리가 공 한 개 면적 이상 (몸·옷·구름 가장자리 같은 다른 물체 제외)
abstract final class RestObjectEvidence {
  // 첫 궤적 점 면적 / 정지 공 면적 하한
  // 움직이는 공의 3프레임 차분 덩어리는 공 원반 이상 (실영상: 공 1.8~3.2배, 신발·장갑·구름 오검출 0.0~0.4배)
  static const double minimumFirstBlobAreaRatio = 1.0;

  /// 첫 궤적 점 면적 / 정지 공 면적 (궤적이 비면 0)
  static double measureFirstBlobAreaRatio(
    List<LaunchTrackPoint> track,
    RestBall restBall,
  ) {
    if (track.isEmpty) return 0;
    final double restBallArea = math.pi * math.pow(restBall.diameter / 2, 2);
    return track.first.area / restBallArea;
  }

  /// 떠난 물체의 첫 덩어리가 공 크기인가 (정지 물체가 공이 아니면 false)
  static bool isFirstBlobBallSized(
    List<LaunchTrackPoint> track,
    RestBall restBall,
  ) => measureFirstBlobAreaRatio(track, restBall) >= minimumFirstBlobAreaRatio;
}
