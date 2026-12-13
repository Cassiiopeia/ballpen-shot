import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_event_finder.dart';

/// 창 하나의 최고 사건: 정지 공 이탈(창 첫 프레임 기준 좌표), 타구음 점수, 창 프레임 번호와 변환(기준 > 프레임)
class AddressWindowEvent {
  const AddressWindowEvent({
    required this.event,
    required this.soundSeconds,
    required this.soundScore,
    required this.frames,
    required this.transforms,
  });

  final RestBallEvent event;
  // 타구음 후보 시각 (영상 시간축, 초)
  final double soundSeconds;
  final double soundScore;
  final List<int> frames;
  final List<PlaneTransform> transforms;

  /// 창 기준 좌표 정지 공 > 그 프레임 화면 좌표 (창 밖 프레임은 가장 가까운 끝 변환)
  ({double x, double y}) restPointAt(int frame) {
    final int position = (frame - frames.first).clamp(0, frames.length - 1);
    return transforms[position].apply(event.x, event.y);
  }
}
