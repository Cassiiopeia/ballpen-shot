import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/video_export_plan.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

import 'video_export_test_support.dart';

const Duration _videoDuration = Duration(seconds: 4);

VideoExportPlan _buildPlan({
  List<BallFlight>? flights,
  TrajectoryStyle style = TrajectoryStyle.fallback,
  bool isFullPathVisible = false,
  double videoFramesPerSecond = 30,
}) {
  return VideoExportPlan.build(
    flights: flights ?? <BallFlight>[createTestFlight()],
    style: style,
    isFullPathVisible: isFullPathVisible,
    videoDuration: _videoDuration,
    videoFramesPerSecond: videoFramesPerSecond,
    fadeOutDuration: TrajectoryFadeOut.duration,
  );
}

void main() {
  final TrajectoryStyle fadingStyle = TrajectoryStyle.fallback.copyWith(
    isFadeOutEnabled: true,
  );
  final TrajectoryStyle holdingStyle = TrajectoryStyle.fallback.copyWith(
    isFadeOutEnabled: false,
  );

  test('궤적이 없으면 빈 계획', () {
    expect(_buildPlan(flights: <BallFlight>[]).isEmpty, isTrue);
    expect(_buildPlan(flights: <BallFlight>[BallFlight()]).isEmpty, isTrue);
  });

  test('페이드 아웃 켬: 첫 점부터 마지막 점 + 1500ms(유지 1s + 사라짐 0.5s)까지 같은 간격으로 나눔', () {
    final VideoExportPlan plan = _buildPlan(style: fadingStyle);

    expect(plan.slots.first.startTime, const Duration(seconds: 1));
    // 1.0s ~ 3.0s (점 구간 0.5s + 페이드 1.5s) / 30fps
    expect(plan.slots.last.endTime, const Duration(milliseconds: 3000));
    expect(plan.slots.length, closeTo(60, 1));
    for (var index = 1; index < plan.slots.length; index++) {
      // 구간이 빈틈·겹침 없이 이어짐
      expect(plan.slots[index].startTime, plan.slots[index - 1].endTime);
    }
  });

  test('각 구간의 그림 시각은 구간 가운데', () {
    final VideoExportPlan plan = _buildPlan(style: fadingStyle);

    for (final OverlayFrameSlot slot in plan.slots) {
      expect(slot.sampleTime, greaterThan(slot.startTime));
      expect(slot.sampleTime, lessThan(slot.endTime));
    }
  });

  test('페이드 아웃 끄면 마지막 모습이 영상 끝까지 남는 유지 구간 하나가 붙음', () {
    final VideoExportPlan plan = _buildPlan(style: holdingStyle);

    expect(plan.slots.last.endTime, _videoDuration);
    expect(plan.slots.last.startTime, const Duration(milliseconds: 1500));
    // 유지 구간은 마지막 점 시각의 모습
    expect(plan.slots.last.sampleTime, const Duration(milliseconds: 1500));
  });

  test('전체 경로 고정이면 영상 전체에 같은 그림 한 장', () {
    final VideoExportPlan plan = _buildPlan(isFullPathVisible: true);

    expect(plan.slots, hasLength(1));
    expect(plan.slots.single.startTime, Duration.zero);
    expect(plan.slots.single.endTime, _videoDuration);
  });

  test('타구가 여럿이면 가장 이른 시작부터 가장 늦은 끝까지', () {
    final VideoExportPlan plan = _buildPlan(
      style: fadingStyle,
      flights: <BallFlight>[
        createTestFlight(startTime: const Duration(milliseconds: 1800)),
        createTestFlight(startTime: const Duration(milliseconds: 500)),
      ],
    );

    expect(plan.slots.first.startTime, const Duration(milliseconds: 500));
    expect(plan.slots.last.endTime, const Duration(milliseconds: 3800));
  });

  test('영상 프레임률이 낮으면 그 값으로 나눔', () {
    final VideoExportPlan plan = _buildPlan(
      style: fadingStyle,
      videoFramesPerSecond: 10,
    );

    expect(plan.slots.length, closeTo(20, 1));
  });

  test('긴 구간은 최대 장수를 넘지 않게 간격을 넓힘', () {
    final VideoExportPlan plan = VideoExportPlan.build(
      flights: <BallFlight>[createTestFlight(startTime: Duration.zero)],
      style: fadingStyle,
      isFullPathVisible: false,
      videoDuration: const Duration(minutes: 5),
      videoFramesPerSecond: 30,
      // 구간이 아주 긴 경우를 만들기 위해 페이드 시간을 늘림
      fadeOutDuration: const Duration(minutes: 4),
    );

    expect(
      plan.slots.length,
      lessThanOrEqualTo(VideoExportPlan.maximumOverlayFrameCount),
    );
    expect(
      plan.slots.last.endTime,
      const Duration(minutes: 4, milliseconds: 500),
    );
  });

  test('영상 끝을 넘는 구간은 영상 길이에서 자름', () {
    final VideoExportPlan plan = _buildPlan(
      style: fadingStyle,
      flights: <BallFlight>[
        createTestFlight(startTime: const Duration(milliseconds: 3600)),
      ],
    );

    expect(plan.slots.last.endTime, _videoDuration);
  });

  test('첫 점이 영상 길이 이후면 빈 계획', () {
    final VideoExportPlan plan = _buildPlan(
      flights: <BallFlight>[
        createTestFlight(startTime: const Duration(seconds: 9)),
      ],
    );

    expect(plan.isEmpty, isTrue);
  });
}
