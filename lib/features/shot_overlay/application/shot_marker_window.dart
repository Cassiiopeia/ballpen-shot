import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';

/// 타구 하나의 표식(타석·타깃)이 보이는 구간
/// 카메라 움직임이 있는 타구는 표본 구간 안에서만 (밖은 보정 값이 끝 값에 멈춰 표식이 화면에 붙음)
class ShotMarkerWindow extends OverlayFadeWindow {
  const ShotMarkerWindow({
    required this.flightIndex,
    required super.start,
    required super.end,
    required super.isSceneFollowing,
    super.isFadeEnabled,
  });

  /// 타구 목록에서의 번호
  final int flightIndex;

  /// 타구별 보이는 구간: 점 있는 타구를 표시 시각순으로 나눠 차례(앞 타구 시각 > 다음 타구 시각)를 줌
  /// 차례를 자르는 2가지: 카메라 움직임 표본 구간, 숨김 시각(장면 컷). 첫 차례는 영상 처음, 마지막 차례는 끝까지
  static List<ShotMarkerWindow> windowsOf(List<BallFlight> flights) {
    final List<int> orderedIndexes =
        <int>[
          for (final (int flightIndex, BallFlight flight) in flights.indexed)
            if (flight.points.isNotEmpty) flightIndex,
        ]..sort(
          (int first, int second) =>
              flights[first].markerTime!.compareTo(flights[second].markerTime!),
        );
    final List<ShotMarkerWindow> windows = <ShotMarkerWindow>[];
    for (final (int order, int flightIndex) in orderedIndexes.indexed) {
      final BallFlight flight = flights[flightIndex];
      Duration? start = order == 0 ? null : flight.markerTime;
      Duration? end = order == orderedIndexes.length - 1
          ? null
          : flights[orderedIndexes[order + 1]].markerTime;
      // 카메라 표본 구간 안으로
      final CameraMotionTrack? motion = flight.cameraMotion;
      if (motion != null) {
        start = _latestOf(start, motion.samples.first.time);
        end = _earliestOf(end, motion.samples.last.time);
      }
      end = _earliestOf(end, flight.visibleUntil);
      // 영상 처음부터면 페이드 없이 바로 보임
      if (start == Duration.zero) start = null;
      if (start != null && end != null && end <= start) continue;
      windows.add(
        ShotMarkerWindow(
          flightIndex: flightIndex,
          start: start,
          end: end,
          isSceneFollowing: motion != null,
        ),
      );
    }
    return windows;
  }

  /// 둘 중 늦은 시각 (null = 제한 없음)
  static Duration? _latestOf(Duration? first, Duration? second) {
    if (first == null) return second;
    if (second == null) return first;
    return first >= second ? first : second;
  }

  /// 둘 중 이른 시각 (null = 제한 없음)
  static Duration? _earliestOf(Duration? first, Duration? second) {
    if (first == null) return second;
    if (second == null) return first;
    return first <= second ? first : second;
  }

  @override
  bool operator ==(Object other) =>
      other is ShotMarkerWindow &&
      other.flightIndex == flightIndex &&
      super == other;

  @override
  int get hashCode => Object.hash(flightIndex, super.hashCode);
}
