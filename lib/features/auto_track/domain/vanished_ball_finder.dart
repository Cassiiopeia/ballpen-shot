import 'gray_frame.dart';
import 'region_frame.dart';
import 'rest_spot_channel.dart';
import 'rest_spot_finder.dart';
import 'vanished_ball.dart';
import 'vanished_ball_input.dart';

/// 정렬한 관심 영역에서: 정지 공 후보 > 임팩트 전 존재 > 뒤 사라짐 > 이탈 프레임 > 남은 대비·비켜난 칸·지면 상관
abstract final class VanishedBallFinder {
  /// 점수가 가장 높은 사라진 공 (없으면 null)
  static VanishedBall? findBest(VanishedBallInput input) {
    VanishedBall? best;
    for (final GrayFrame Function(RegionFrame frame) pickChannel
        in <GrayFrame Function(RegionFrame)>[
          (RegionFrame frame) => frame.brightness,
          (RegionFrame frame) => frame.blue,
        ]) {
      final RestSpotChannel channel = RestSpotChannel(input, pickChannel);
      for (final RestSpot spot in RestSpotFinder.find(
        channel.previousMedian,
        minimumDiameter: input.region.minimumBallDiameter,
      )) {
        final VanishedBall? ball = channel.judge(spot);
        if (ball != null && (best == null || ball.score > best.score)) {
          best = ball;
        }
      }
    }
    return best;
  }
}
