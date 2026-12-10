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

/// 실측 생크 좌표(정지 공 (815, 1571)): 타구 직후 3프레임 > 몸 앞을 지나 5프레임 안 보임 > 느려진 공
class _HiddenSlowingPeakSource implements FlightPeakSource {
  static const Map<int, (double, double)> ballByFrame = <int, (double, double)>{
    1: (724, 1478),
    2: (649, 1368),
    3: (593, 1290),
    9: (425, 1099),
    10: (409, 1088),
    11: (394, 1087),
  };

  @override
  Future<List<HeatmapPeak>?> findPeaksInBox(
    int frame,
    double left,
    double top,
    double right,
    double bottom,
  ) async => <HeatmapPeak>[
    if (ballByFrame[frame] case (final double x, final double y))
      HeatmapPeak(x: x, y: y, probability: 0.4),
  ];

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

  test('가려졌다 느려져 나타난 공은 다시 잇기 설정에서만 이어짐 (#430)', () async {
    Future<int> lastFrameWith(BallFlightTrackerSettings settings) async =>
        (await BallFlightTracker.track(
          _HiddenSlowingPeakSource(),
          restX: 815,
          restY: 1571,
          impactFrame: 0,
          lastFrame: 30,
          settings: settings,
        )).last.frame;

    expect(await lastFrameWith(BallFlightTrackerSettings.m5Frozen), 3);
    expect(
      await lastFrameWith(BallFlightTrackerSettings.gapRescue),
      greaterThanOrEqualTo(10),
    );
  });
}
