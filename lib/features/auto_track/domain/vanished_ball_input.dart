import 'foot_region_locator.dart';
import 'region_frame.dart';

/// 구간 하나의 입력: 관심 영역, 구간 전 프레임의 원본 해상도 영역, fps
class VanishedBallInput {
  const VanishedBallInput({
    required this.region,
    required this.frames,
    required this.framesPerSecond,
  });

  final FootRegion region;
  // 구간 안 순서
  final List<RegionFrame> frames;
  final double framesPerSecond;
}
