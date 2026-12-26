import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 보관함 미리보기 사진을 뽑을 영상 시각 결정
/// 카메라가 따라간 타구가 있으면 끝 프레임(편집 화면이 보여 주는 장면), 아니면 기본 장면(null)
class ShotThumbnailFrame {
  const ShotThumbnailFrame._();

  /// 기본 장면 추출 시각: 아이폰 영상은 첫 프레임이 0초보다 늦어 0초 추출 실패
  static const Duration defaultTime = Duration(milliseconds: 100);

  /// 사진을 뽑을 시각 (null: 기본 장면)
  static Duration? desiredTimeOf(ShotContent content) =>
      desiredTimeOfFlights(content.flights);

  /// 타구만 아는 곳(저장 화면)의 같은 결정
  static Duration? desiredTimeOfFlights(List<BallFlight> flights) {
    for (final BallFlight flight in flights) {
      final motion = flight.cameraMotion;
      if (motion == null || flight.curve.isEmpty) continue;
      if (flight.isLandingSameInThumbnail) continue;
      final Duration endTime = motion.samples.last.time;
      return endTime > defaultTime ? endTime : null;
    }
    return null;
  }
}
