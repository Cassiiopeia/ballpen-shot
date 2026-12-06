import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_landing_stage.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_landing_extrapolator.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight_fitter.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

// 분석 해상도 (세로 영상), 정지 공 자리 (픽셀), 임팩트 시각 (초)
const double _frameWidth = 360;
const double _frameHeight = 640;
const TimedPixelPoint _ballPoint = (timeSeconds: 2, x: 210, y: 540);
const double _frameSeconds = 1 / 30;

/// 정답 비행: 뒤에서 찍은 7번 아이언급 타구 (지평선 화면 60%)
PerspectiveFlight _buildTruthFlight({
  double speedMetersPerSecond = 45,
  double elevationRadians = 0.32,
}) => PerspectiveFlight(
  ballPoint: _ballPoint,
  launchTimeSeconds: _ballPoint.timeSeconds,
  speedMetersPerSecond: speedMetersPerSecond,
  elevationRadians: elevationRadians,
  headingRadians: -0.08,
  backspinRpm: 6000,
  sideLiftRatio: 0.1,
  horizonY: _frameHeight * 0.6,
  focalLengthPixels: 1.3 * _frameWidth,
  cameraHeightMeters: PerspectiveFlightFitter.cameraHeightMeters,
  frameWidth: _frameWidth,
);

/// 정답 비행에서 관측 구간 점 (프레임마다, 0.3px 크기의 고정 흔들림)
List<TimedPixelPoint> _observe(PerspectiveFlight truth, double untilSeconds) =>
    <TimedPixelPoint>[
      for (
        double time = _ballPoint.timeSeconds + _frameSeconds;
        time <= untilSeconds;
        time += _frameSeconds
      )
        if (truth.positionAt(time) case final ({double x, double y}) position)
          (
            timeSeconds: time,
            x: position.x + 0.3 * math.sin(time * 37),
            y: position.y + 0.3 * math.cos(time * 53),
          ),
    ];

TrajectoryPoint _toTrajectoryPoint(TimedPixelPoint point) => TrajectoryPoint(
  time: Duration(microseconds: (point.timeSeconds * 1e6).round()),
  position: Offset(point.x / _frameWidth, point.y / _frameHeight),
);

/// 관측 경로 후보: 정지 공 + 편집 점 + 관측 점(launchPoints), 끝 옅은 구간
AutoTrackCandidate _buildObservedCandidate({
  required List<TrajectoryPoint> points,
  required List<TrajectoryPoint> launchPoints,
  List<TrajectoryVirtualSpan> virtualSpans = const <TrajectoryVirtualSpan>[],
}) => AutoTrackCandidate(
  impactTime: points.first.time,
  confidence: 1,
  kind: ImpactCandidateKind.ballLaunch,
  points: points,
  launchPoints: launchPoints,
  hasTrajectoryDraft: false,
  isObservedTrack: true,
  clickScore: 1,
  screenSpeedDiametersPerSecond: 0,
  launchSpeedMetersPerSecond: null,
  isSlowMotionSuspected: false,
  virtualSpans: virtualSpans,
);

/// 현장 영상 관측 값 (밀리초, 가로 비율, 세로 비율) > 점
List<TrajectoryPoint> _toFieldPoints(List<(int, double, double)> values) =>
    <TrajectoryPoint>[
      for (final (int milliseconds, double x, double y) in values)
        TrajectoryPoint(
          time: Duration(milliseconds: milliseconds),
          position: Offset(x, y),
        ),
    ];

/// 현장 후보 > 착지 외삽 (세로 1080x1920 비율)
AutoTrackCandidate _extendField(AutoTrackCandidate candidate) =>
    FlightLandingStage.extendOne(candidate, frameWidth: 360, frameHeight: 640);

/// 착지 외삽 표 (#249): 원근 비행 맞춤, 신뢰도, 단계 적용, 현장 회귀 (비행 시뮬 표에 이어 실행)
TestRows flightLandingExtrapolationRows() => <String, void Function()>{
  '상승 1.2초만 보고 맞추면 착지 시각·자리가 정답 비행과 가깝고, 꼬리가 마지막 관측 점에서 이어짐': () {
    final PerspectiveFlight truth = _buildTruthFlight();
    final List<TimedPixelPoint> observed = _observe(truth, 3.2);
    final PerspectiveFlight flight = PerspectiveFlightFitter.fit(
      ballPoint: _ballPoint,
      points: observed,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
    )!;
    final FlightLandingTail tail = FlightLandingExtrapolator.extend(
      flight: flight,
      observed: observed,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
    )!;
    expect(tail.isLandingReached, isTrue);
    // 착지 시각 오차: 비행 시간의 15% 이내 (관측 1.2초로는 먼 하강 속도가 덜 정해짐)
    final double flightSeconds =
        truth.landingTimeSeconds - _ballPoint.timeSeconds;
    expect(
      (tail.points.last.timeSeconds - truth.landingTimeSeconds).abs(),
      lessThan(flightSeconds * 0.15),
    );
    final ({double x, double y}) truthLanding = truth.positionAt(
      truth.landingTimeSeconds - 1e-6,
    )!;
    // 착지 자리 오차: 짧은 변의 4% 이내
    expect(
      math.sqrt(
        math.pow(tail.points.last.x - truthLanding.x, 2) +
            math.pow(tail.points.last.y - truthLanding.y, 2),
      ),
      lessThan(_frameWidth * 0.04),
    );
    final TimedPixelPoint first = tail.points.first;
    expect(
      math.sqrt(
        math.pow(first.x - observed.last.x, 2) +
            math.pow(first.y - observed.last.y, 2),
      ),
      lessThan(_frameWidth * 0.03),
    );
    // 꼬리는 화면에서 다시 내려와 끝남 (착지는 꼬리 최고점보다 짧은 변 10% 넘게 아래)
    final double apexY = tail.points
        .map((TimedPixelPoint point) => point.y)
        .reduce(math.min);
    expect(tail.points.last.y - apexY, greaterThan(_frameWidth * 0.1));
  },
  '정점 높이가 현실 범위 밖인 낮은 타구는 외삽하지 않음': () {
    final PerspectiveFlight lowTruth = _buildTruthFlight(
      speedMetersPerSecond: 18,
      elevationRadians: 0.06,
    );
    final List<TimedPixelPoint> observed = _observe(lowTruth, 2.5);
    final PerspectiveFlight? flight = PerspectiveFlightFitter.fit(
      ballPoint: _ballPoint,
      points: observed,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
    );
    expect(
      flight == null ||
          FlightLandingExtrapolator.extend(
                flight: flight,
                observed: observed,
                frameWidth: _frameWidth,
                frameHeight: _frameHeight,
              ) ==
              null,
      isTrue,
    );
  },
  '단계: 관측 경로 후보 끝 옅은 구간을 빼고 꼬리 점·외삽 꼬리를 붙임, 관측 점은 그대로': () {
    final List<TimedPixelPoint> observed = _observe(_buildTruthFlight(), 3.2);
    final List<TrajectoryPoint> pickedPoints = <TrajectoryPoint>[
      _toTrajectoryPoint(_ballPoint),
      for (int index = 5; index < observed.length; index += 6)
        _toTrajectoryPoint(observed[index]),
      _toTrajectoryPoint(observed.last),
    ];
    final Duration lastTime = pickedPoints.last.time;
    final AutoTrackCandidate candidate = _buildObservedCandidate(
      points: pickedPoints,
      launchPoints: <TrajectoryPoint>[
        for (final TimedPixelPoint point in observed) _toTrajectoryPoint(point),
      ],
      virtualSpans: <TrajectoryVirtualSpan>[
        TrajectoryVirtualSpan(
          start: lastTime - const Duration(milliseconds: 100),
          end: lastTime,
        ),
      ],
    );
    final AutoTrackCandidate extended = FlightLandingStage.extendOne(
      candidate,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
    );
    expect(extended.points.take(pickedPoints.length), pickedPoints);
    expect(extended.points.length, greaterThan(pickedPoints.length + 10));
    expect(extended.virtualSpans, isEmpty);
    expect(extended.extrapolatedTail!.start, lastTime);
    expect(extended.extrapolatedTail!.isLandingReached, isTrue);
    expect(FlightLandingStage.isEligible(extended), isFalse);
  },
  '현장 02:15 (오르막 착지): 땅 근처까지 본 하강은 관측 끝에서 0.1초 안에 착지 표시, 화면 아래로 내리꽂지 않음': () {
    final AutoTrackCandidate candidate = _buildObservedCandidate(
      points: _toFieldPoints(<(int, double, double)>[
        (16169, 0.4087, 0.7417), (16203, 0.4453, 0.6276), //
        (16303, 0.4917, 0.4929), (16836, 0.5754, 0.3247), //
        (18003, 0.6347, 0.3428), (19436, 0.6576, 0.4668), //
      ]),
      launchPoints: _toFieldPoints(<(int, double, double)>[
        (16203, 0.4453, 0.6276), (16336, 0.502, 0.4658), //
        (16469, 0.531, 0.3958), (16603, 0.5501, 0.3584), //
        (16736, 0.5654, 0.3361), (16869, 0.5776, 0.3233), //
        (17003, 0.588, 0.316), (17136, 0.5971, 0.3127), //
        (17269, 0.6059, 0.3129), (17403, 0.6122, 0.3152), //
        (17536, 0.6189, 0.3193), (17670, 0.6243, 0.3243), //
        (17803, 0.6286, 0.3314), (17936, 0.6324, 0.3392), //
        (18070, 0.6363, 0.3479), (18203, 0.6388, 0.3575), //
        (18370, 0.6418, 0.3702), (18503, 0.6436, 0.3811), //
        (18870, 0.648, 0.4133), (19103, 0.6508, 0.4352), //
        (19236, 0.6538, 0.4474), (19370, 0.6556, 0.4602), //
      ]),
    );
    final AutoTrackCandidate extended = _extendField(candidate);
    final TrajectoryPoint lastObserved = candidate.points.last;
    final TrajectoryPoint landing = extended.points.last;
    expect(extended.extrapolatedTail!.isLandingReached, isTrue);
    expect(
      landing.time - lastObserved.time,
      lessThanOrEqualTo(const Duration(milliseconds: 101)),
    );
    // 착지 자리: 관측 끝에서 세로 3% 안 (평지 가정 착지 0.6 아래로 내려가지 않음)
    expect(
      (landing.position.dy - lastObserved.position.dy).abs(),
      lessThan(0.03),
    );
  },
  '현장 05:24 (사용자 화면 11:39 회귀): 시작점은 정지 공 그대로, 꼬리는 관측 끝에서 이어져 왼쪽 진행 그대로 착지까지 내려옴':
      () {
        final AutoTrackCandidate candidate = _buildObservedCandidate(
          points: _toFieldPoints(<(int, double, double)>[
            (19203, 0.6852, 0.805), (19470, 0.3328, 0.4698), //
            (19537, 0.3242, 0.4575), (19603, 0.3179, 0.4482), //
            (19803, 0.3054, 0.4292), (20070, 0.2964, 0.4151), //
          ]),
          launchPoints: _toFieldPoints(<(int, double, double)>[
            (19470, 0.3333, 0.4698), (19537, 0.3231, 0.4578), //
            (19570, 0.3204, 0.4526), (19603, 0.3167, 0.4484), //
            (19637, 0.3139, 0.4443), (19670, 0.312, 0.4406), //
            (19703, 0.3102, 0.4375), (19737, 0.3083, 0.4344), //
            (19770, 0.3065, 0.4318), (19803, 0.3056, 0.4292), //
            (19837, 0.3046, 0.4266), (20003, 0.3, 0.4177), //
            (20070, 0.2991, 0.4146), //
          ]),
          virtualSpans: const <TrajectoryVirtualSpan>[
            TrajectoryVirtualSpan(
              start: Duration(microseconds: 19970037),
              end: Duration(microseconds: 20070037),
            ),
          ],
        );
        final AutoTrackCandidate extended = _extendField(candidate);
        final TrajectoryPoint lastObserved = candidate.points.last;
        final List<TrajectoryPoint> tail = extended.points
            .skip(candidate.points.length)
            .toList();
        expect(extended.points.first, candidate.points.first);
        expect(extended.extrapolatedTail!.isLandingReached, isTrue);
        expect(
          (tail.first.position - lastObserved.position).distance,
          lessThan(0.03),
        );
        // 골퍼·정지 공 쪽(오른쪽)으로 되돌아오지 않음, 꼬리 끝은 꼬리 최고점보다 아래(착지)
        for (final TrajectoryPoint point in tail) {
          expect(point.position.dx, lessThan(lastObserved.position.dx + 0.03));
        }
        final double highestTailY = tail
            .map((TrajectoryPoint point) => point.position.dy)
            .reduce(math.min);
        expect(tail.last.position.dy - highestTailY, greaterThan(0.03));
      },
};
