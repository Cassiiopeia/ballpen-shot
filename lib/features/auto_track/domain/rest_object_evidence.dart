import 'dart:math' as math;

import 'launch_track_linker.dart';
import 'rest_ball.dart';

/// 정지해 있던 물체가 공이었는지 보는 물리 근거 (공이 아니면 발사로 보지 않음)
/// 근거 1개: 떠난 물체의 첫 움직임 덩어리가 공 한 개 면적 이상 (몸·옷·구름 가장자리 같은 다른 물체 제외)
/// 원본 해상도에서 확인한 공은 예외: 발사 직후 안 끊긴 궤적이면 하한 완화
abstract final class RestObjectEvidence {
  // 첫 궤적 점 면적 / 정지 공 면적 하한
  // 움직이는 공의 3프레임 차분 덩어리는 공 원반 이상 (실영상: 공 1.8~3.2배, 신발·장갑·구름 오검출 0.0~0.4배)
  static const double minimumFirstBlobAreaRatio = 1.0;

  // 원본 해상도에서 확인한 공의 첫 점 면적 하한 (공 면적 대비)
  // 실영상 12/3: 실제 공 0.76~0.99 · 0.32, 잔디 파편·잎 흔들림 0.09~0.21 > 틀린 선보다 놓침을 택해 0.5
  static const double minimumVerifiedFirstBlobAreaRatio = 0.5;

  /// 확인된 공의 발사로 믿을 궤적: 발사 직후 안 끊김 + 첫 덩어리가 공 크기의 절반 이상
  static bool isCredibleVerifiedLaunch(
    List<LaunchTrackPoint> track,
    RestBall restBall,
  ) =>
      LaunchTrackLinker.hasUnbrokenStart(track) &&
      measureFirstBlobAreaRatio(track, restBall) >=
          minimumVerifiedFirstBlobAreaRatio;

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
