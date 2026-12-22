import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_landing_stage.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_landing_completer.dart';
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

/// 단계용 합성 후보: 정답 비행 상승 1.2초, 편집 점은 관측 점 6개마다 (끝 옅은 구간 길이 선택)
AutoTrackCandidate _buildSyntheticCandidate({
  Duration endFadeDuration = Duration.zero,
}) {
  final List<TimedPixelPoint> observed = _observe(_buildTruthFlight(), 3.2);
  final TrajectoryPoint lastPoint = _toTrajectoryPoint(observed.last);
  return _buildObservedCandidate(
    points: <TrajectoryPoint>[
      _toTrajectoryPoint(_ballPoint),
      for (int index = 5; index < observed.length; index += 6)
        _toTrajectoryPoint(observed[index]),
      lastPoint,
    ],
    launchPoints: <TrajectoryPoint>[
      for (final TimedPixelPoint point in observed) _toTrajectoryPoint(point),
    ],
    virtualSpans: <TrajectoryVirtualSpan>[
      if (endFadeDuration > Duration.zero)
        TrajectoryVirtualSpan(
          start: lastPoint.time - endFadeDuration,
          end: lastPoint.time,
        ),
    ],
  );
}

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
  '착지 완성(#326): 상승 0.3초 또는 0.15초 간격 점 4개만 봐도 착지까지 잇고 착지 자리가 정답 비행과 가까움': () {
    final PerspectiveFlight truth = _buildTruthFlight();
    final ({double x, double y}) truthLanding = truth.positionAt(
      truth.landingTimeSeconds - 1e-6,
    )!;
    for (final List<TimedPixelPoint> observed in <List<TimedPixelPoint>>[
      _observe(truth, 2.3),
      <TimedPixelPoint>[
        for (final double time in <double>[2.15, 2.3, 2.45, 2.6])
          (
            timeSeconds: time,
            x: truth.positionAt(time)!.x,
            y: truth.positionAt(time)!.y,
          ),
      ],
    ]) {
      final CompletedLandingTail tail = FlightLandingCompleter.complete(
        ballPoint: _ballPoint,
        observed: observed,
        frameWidth: _frameWidth,
        frameHeight: _frameHeight,
      )!;
      expect(tail.isLandingReached, isTrue);
      // 착지 자리 오차: 짧은 변의 8% 이내 (상승 일부만 봐서 먼 하강은 덜 정해짐)
      expect(
        math.sqrt(
          math.pow(tail.points.last.x - truthLanding.x, 2) +
              math.pow(tail.points.last.y - truthLanding.y, 2),
        ),
        lessThan(_frameWidth * 0.08),
      );
    }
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
  '단계: 관측 경로 후보 끝 옅은 구간을 빼고 꼬리 점·외삽 꼬리를 붙임, 관측 점은 맞춘 비행 위로 옮기고 오탐 끝 점도 꼬리와 이어짐':
      () {
        final AutoTrackCandidate candidate = _buildSyntheticCandidate(
          endFadeDuration: const Duration(milliseconds: 100),
        );
        final List<TrajectoryPoint> pickedPoints = candidate.points;
        final Duration lastTime = pickedPoints.last.time;
        final AutoTrackCandidate extended = FlightLandingStage.extendOne(
          candidate,
          frameWidth: _frameWidth,
          frameHeight: _frameHeight,
        );
        // 첫 점(정지 공)은 그대로, 나머지는 같은 시각의 맞춘 비행 위로 (합성 흔들림 0.3px 안)
        expect(extended.points.first, pickedPoints.first);
        for (int index = 1; index < pickedPoints.length; index++) {
          expect(extended.points[index].time, pickedPoints[index].time);
          expect(
            (extended.points[index].position - pickedPoints[index].position)
                    .distance *
                _frameWidth,
            lessThan(1),
          );
        }
        expect(extended.points.length, greaterThan(pickedPoints.length + 10));
        expect(extended.virtualSpans, isEmpty);
        expect(extended.extrapolatedTail!.start, lastTime);
        expect(extended.extrapolatedTail!.isLandingReached, isTrue);
        expect(FlightLandingStage.isEligible(extended), isFalse);
        // 마지막 점이 옆으로 20px 튄 오탐이어도 선이 꼬리로 갈고리 없이 이어짐 (끝 점 > 꼬리 첫 점이 한 걸음 거리)
        final List<TrajectoryPoint> hookedPoints = <TrajectoryPoint>[
          ...pickedPoints.take(pickedPoints.length - 1),
          TrajectoryPoint(
            time: lastTime,
            position:
                pickedPoints.last.position + const Offset(20 / _frameWidth, 0),
          ),
        ];
        final AutoTrackCandidate hookedExtended = FlightLandingStage.extendOne(
          _buildObservedCandidate(
            points: hookedPoints,
            launchPoints: candidate.launchPoints,
          ),
          frameWidth: _frameWidth,
          frameHeight: _frameHeight,
        );
        final int lastPickedIndex = hookedPoints.length - 1;
        expect(
          (hookedExtended.points[lastPickedIndex + 1].position -
                      hookedExtended.points[lastPickedIndex].position)
                  .distance *
              _frameWidth,
          lessThan(8),
        );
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
  '영상 끝이 착지보다 먼저면 꼬리는 영상 끝에서 끝나고 착지 표시 없음, 옅게 그리지 않음': () {
    final AutoTrackCandidate candidate = _buildSyntheticCandidate();
    final Duration videoEnd =
        candidate.points.last.time + const Duration(seconds: 1);
    final AutoTrackCandidate extended = FlightLandingStage.extendOne(
      candidate,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
      videoDurationSeconds: videoEnd.inMicroseconds / 1e6,
    );
    expect(extended.points.last.time, lessThanOrEqualTo(videoEnd));
    expect(
      extended.points.last.time,
      greaterThan(videoEnd - const Duration(milliseconds: 10)),
    );
    expect(extended.extrapolatedTail!.isLandingReached, isFalse);
    expect(extended.virtualSpans, isEmpty);
  },
  '현장 564cb4f2 (언덕 위 그린): 하강을 조금만 본 맞춤은 오차 3px라도 착지까지 잇지 않음, 짧은 꼬리 전체를 옅게': () {
    final AutoTrackCandidate candidate = _buildObservedCandidate(
      points: _toFieldPoints(<(int, double, double)>[
        (5301, 0.6004, 0.8531), (5401, 0.6038, 0.6203), //
        (5735, 0.6084, 0.4057), (5935, 0.6070, 0.3720), //
        (6368, 0.6014, 0.3703), (7068, 0.5752, 0.4344), //
      ]),
      launchPoints: _toFieldPoints(<(int, double, double)>[
        (5335, 0.6028, 0.7484), (5368, 0.6065, 0.6792), //
        (5401, 0.6037, 0.6203), (5435, 0.6046, 0.5771), //
        (5468, 0.6065, 0.5422), (5501, 0.6074, 0.5141), //
        (5535, 0.6056, 0.4891), (5568, 0.6046, 0.4693), //
        (5601, 0.6083, 0.4521), (5635, 0.6074, 0.4375), //
        (5668, 0.6083, 0.4250), (5701, 0.6083, 0.4146), //
        (5735, 0.6083, 0.4057), (5768, 0.6083, 0.3984), //
        (5801, 0.6074, 0.3917), (5835, 0.6083, 0.3854), //
        (5868, 0.6065, 0.3812), (5901, 0.6074, 0.3771), //
        (5935, 0.6074, 0.3734), (5968, 0.6074, 0.3714), //
        (6001, 0.6065, 0.3693), (6035, 0.6065, 0.3672), //
        (6068, 0.6065, 0.3661), (6102, 0.6065, 0.3656), //
        (6135, 0.6056, 0.3656), (6168, 0.6046, 0.3656), //
        (6202, 0.6037, 0.3661), (6235, 0.6037, 0.3667), //
        (6268, 0.6028, 0.3672), (6302, 0.6019, 0.3682), //
        (6335, 0.6009, 0.3698), (6368, 0.6000, 0.3708), //
        (6435, 0.5991, 0.3750), (6468, 0.5981, 0.3771), //
        (6502, 0.5963, 0.3786), (6535, 0.5963, 0.3823), //
        (6568, 0.5944, 0.3839), (6602, 0.5935, 0.3865), //
        (6635, 0.5926, 0.3896), (6668, 0.5917, 0.3922), //
        (6735, 0.5898, 0.3984), (6868, 0.5843, 0.4115), //
        (6902, 0.5824, 0.4151), (6935, 0.5815, 0.4188), //
        (7002, 0.5787, 0.4266), (7035, 0.5769, 0.4302), //
        (7068, 0.5750, 0.4344), //
      ]),
    );
    final AutoTrackCandidate extended = _extendField(candidate);
    final Duration lastObservedTime = candidate.points.last.time;
    expect(extended.extrapolatedTail!.isLandingReached, isFalse);
    // 꼬리는 1초 이하, 관측 끝부터 꼬리 끝까지 끝 가상 구간(옅게)
    expect(
      extended.points.last.time - lastObservedTime,
      lessThanOrEqualTo(const Duration(milliseconds: 1001)),
    );
    expect(extended.virtualSpans.single.start, lastObservedTime);
    expect(extended.virtualSpans.single.end, extended.points.last.time);
    // 예전 착지점(세로 0.66, 실제 공은 0.59 근처)까지 내려가지 않음
    expect(extended.points.last.position.dy, lessThan(0.6));
  },
  '단계 맞춤을 별도 isolate 에서 해도 메인 isolate 맞춤과 같은 꼬리 (#281)': () async {
    final AutoTrackCandidate candidate = _buildSyntheticCandidate();
    final AutoTrackCandidate onMainIsolate = FlightLandingStage.extendOne(
      candidate,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
    );
    final AutoTrackCandidate offMainIsolate =
        await FlightLandingStage.extendOneOffMainIsolate(
          candidate,
          frameWidth: _frameWidth,
          frameHeight: _frameHeight,
        );
    expect(offMainIsolate.points, onMainIsolate.points);
    expect(
      offMainIsolate.extrapolatedTail!.isLandingReached,
      onMainIsolate.extrapolatedTail!.isLandingReached,
    );
  },
  '실제 안드로이드 영상(#621): 멀어져 7점만 보인 수직 상승도 맞춰 정점에서 머물다 내려오는 완전 신뢰 꼬리': () {
    // 삼성 HLG 영상(5.0~5.4초, 360x640 분석 좌표)에서 눈으로 확인한 공 위치와 일치한 관측 점
    final List<TimedPixelPoint> observed = <TimedPixelPoint>[
      (timeSeconds: 5.000, x: 230, y: 323),
      (timeSeconds: 5.033, x: 228, y: 297),
      (timeSeconds: 5.067, x: 227, y: 280),
      (timeSeconds: 5.133, x: 225, y: 256),
      (timeSeconds: 5.167, x: 225, y: 249),
      (timeSeconds: 5.267, x: 224, y: 231),
      (timeSeconds: 5.400, x: 223, y: 216),
    ];
    final PerspectiveFlight flight = PerspectiveFlightFitter.fit(
      ballPoint: (timeSeconds: 4.966, x: 237.3, y: 544.1),
      points: observed,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
    )!;
    final FlightLandingTail tail = FlightLandingExtrapolator.extend(
      flight: flight,
      observed: observed,
      frameWidth: _frameWidth,
      frameHeight: _frameHeight,
      videoEndSeconds: 13.69,
    )!;
    expect(tail.isFullTrust, isTrue);
    // 꼬리는 화면에서 더 올라간 뒤(정점) 다시 내려옴
    final double apexY = tail.points
        .map((TimedPixelPoint point) => point.y)
        .reduce(math.min);
    expect(apexY, lessThan(observed.last.y - 15));
    expect(tail.points.last.y, greaterThan(apexY + 50));
    // 현실 한계: 정점/캐리 비 0.08~0.16, 발사각 8~20도, 정점 40m 이하
    expect(
      flight.apexHeightMeters / flight.carryMeters,
      inInclusiveRange(0.08, 0.16),
    );
    expect(flight.elevationRadians, inInclusiveRange(0.14, 0.35));
    expect(flight.apexHeightMeters, lessThan(40));
    // 착지 시각 뒤 점 없음, 정지 공 아래(화면 세로)로 내려가지 않음
    expect(
      tail.points.last.timeSeconds,
      lessThanOrEqualTo(flight.landingTimeSeconds + 1e-6),
    );
    expect(tail.isLandingReached, isTrue);
    // 화면 y는 아래로 커지므로 하강선이 착지 링을 지나 되돌아오면 안 된다.
    expect(
      tail.points.map((point) => point.y).reduce(math.max),
      tail.points.last.y,
    );
    // 곧게 나가는 샷: 하강의 화면 길이가 상승 길이보다 짧음 (멀어질수록 화면 움직임이 줄어듦)
    final double ascentPixels = 544.1 - apexY;
    expect(tail.points.last.y - apexY, lessThan(ascentPixels));
  },
};
