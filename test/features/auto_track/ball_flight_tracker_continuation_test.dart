import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_flight_tracker_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/heatmap_plane.dart';
import 'package:flutter_test/flutter_test.dart';

/// 합성 비행 공: 정지 공 (500, 1500) > 이탈 뒤 프레임마다 포물선 위 봉우리 1개 (lastBallFrame 까지)
class _ParabolaPeakSource implements FlightPeakSource {
  _ParabolaPeakSource({required this.lastBallFrame});

  final int lastBallFrame;

  static ({double x, double y}) ballAt(int frame) =>
      (x: 500 - 4.0 * frame, y: 1500 - 40.0 * frame + 0.5 * frame * frame);

  @override
  Future<List<HeatmapPeak>?> findPeaksInBox(
    int frame,
    double left,
    double top,
    double right,
    double bottom,
  ) async {
    if (frame < 1 || frame > lastBallFrame) return const <HeatmapPeak>[];
    final ({double x, double y}) ball = ballAt(frame);
    final bool isInside =
        ball.x >= left && ball.x <= right && ball.y >= top && ball.y <= bottom;
    return isInside
        ? <HeatmapPeak>[HeatmapPeak(x: ball.x, y: ball.y, probability: 0.9)]
        : const <HeatmapPeak>[];
  }

  @override
  void onForwardFrameReached(int frame, {required int keepThroughFrame}) {}
}

Future<List<FlightChainPoint>> _track(
  _ParabolaPeakSource source, {
  int? continueThroughFrame,
}) => BallFlightTracker.track(
  source,
  restX: 500,
  restY: 1500,
  impactFrame: 0,
  lastFrame: 30,
  settings: BallFlightTrackerSettings.m5Frozen,
  continueThroughFrame: continueThroughFrame,
);

void main() {
  test('원본 범위 끝까지 살아 있는 연쇄는 이어 간 범위까지 이어짐 (앞부분 그대로, #233)', () async {
    final _ParabolaPeakSource source = _ParabolaPeakSource(lastBallFrame: 60);
    final List<FlightChainPoint> original = await _track(source);
    final List<FlightChainPoint> continued = await _track(
      source,
      continueThroughFrame: 50,
    );

    expect(original.last.frame, 30);
    expect(continued.last.frame, 50);
    expect(continued.sublist(0, original.length), original);
  });

  test('원본 범위 안에서 끝난 연쇄는 이어 가지 않음', () async {
    final _ParabolaPeakSource source = _ParabolaPeakSource(lastBallFrame: 15);
    final List<FlightChainPoint> original = await _track(source);
    final List<FlightChainPoint> continued = await _track(
      source,
      continueThroughFrame: 50,
    );

    expect(original.last.frame, 15);
    expect(continued, original);
  });
}
