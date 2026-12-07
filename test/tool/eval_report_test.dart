import 'package:ballpen_shot/features/auto_track/domain/perspective_flight.dart';
import 'package:ballpen_shot/features/auto_track/domain/perspective_flight_fitter.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/eval/eval_report.dart';
import '../../tool/eval/trajectory_head_speed_check.dart';
import '../support/table_test_runner.dart';

/// 영상 한 개짜리 평가 결과
EvaluationReport _createReport({
  int matched = 2,
  int falseConfirmed = 0,
  int frameError = 1,
}) => EvaluationReport(
  createdAt: '2026-12-03T10:00:00',
  branch: 'main',
  commit: 'abc1234',
  conditions: 'audio=original',
  isPartial: false,
  videos: <VideoMetric>[
    VideoMetric(
      key: './swing.mp4',
      framesPerSecond: 30,
      truthSeconds: <double>[1, 2],
      confirmedCount: matched + falseConfirmed,
      matchedConfirmedCount: matched,
      falseConfirmedCount: falseConfirmed,
      possibleCount: 0,
      frameErrorByTruthFrame: <String, int>{'30': frameError},
      processingMilliseconds: 1000,
      candidates: const <CandidateMetric>[],
    ),
  ],
);

/// 자동 감지 타구 (점: 시각 초, 정규화 x, y), 30fps 360x640 기준 머리 속도 검사
TrajectoryHeadSpeedReport _measureHeadSpeed(
  List<(double, double, double)> values, {
  double? tailStartSeconds,
}) {
  Duration toTime(double seconds) =>
      Duration(microseconds: (seconds * 1e6).round());
  final BallFlight flight = BallFlight(
    points: <TrajectoryPoint>[
      for (final (double seconds, double x, double y) in values)
        TrajectoryPoint(time: toTime(seconds), position: Offset(x, y)),
    ],
    impactTime: toTime(values.first.$1),
    isObservedTrack: true,
    extrapolatedTail: tailStartSeconds == null
        ? null
        : TrajectoryExtrapolatedTail(
            start: toTime(tailStartSeconds),
            isLandingReached: false,
          ),
  );
  return TrajectoryHeadSpeedCheck.measure(
    flight,
    framesPerSecond: 30,
    frameWidthPixels: 360,
    frameHeightPixels: 640,
  );
}

/// 잡음 없는 원근 비행 (카메라 가까이, 낮은 탄도, 발사가 임팩트 프레임 끝) > 프레임마다 점 2.5초
List<(double, double, double)> _sampleCloseCameraFlight() {
  const double width = 360, height = 640, impactSeconds = 2, fps = 30;
  final PerspectiveFlight truth = PerspectiveFlight(
    ballPoint: (timeSeconds: impactSeconds, x: 200, y: 560),
    launchTimeSeconds: impactSeconds + 0.99 / fps,
    speedMetersPerSecond: 40,
    elevationRadians: 0.12,
    headingRadians: 0,
    backspinRpm: 5000,
    sideLiftRatio: 0,
    horizonY: height * 0.2,
    focalLengthPixels: width,
    cameraHeightMeters: PerspectiveFlightFitter.cameraHeightMeters,
    frameWidth: width,
  );
  return <(double, double, double)>[
    for (int frame = 0; frame < fps * 2.5; frame++)
      if (impactSeconds + frame / fps case final double seconds)
        if (seconds < truth.launchTimeSeconds)
          (seconds, 200 / width, 560 / height)
        else if (truth.positionAt(seconds) case (:final x, :final y))
          (seconds, x / width, y / height),
  ];
}

void main() {
  testRows(
    '평가 도구 표: 결과 md 회귀 판정, 선 머리 속도 급변·이음매·화면 밖 재진입 (#133)',
    <String, void Function()>{
      '결과 md를 다시 읽어 확정 감소·오검출 증가·프레임 오차 증가만 회귀': () {
        final EvaluationReport baseline = EvaluationReport.fromMarkdown(
          _createReport().toMarkdown(baseline: null, confusionSection: '라벨 없음'),
        )!;
        List<String> compare(EvaluationReport current) =>
            findRegressions(baseline: baseline, current: current);

        expect(compare(_createReport()), isEmpty);
        expect(compare(_createReport(matched: 3, frameError: 0)), isEmpty);
        expect(
          compare(_createReport(matched: 1, falseConfirmed: 1, frameError: 2)),
          hasLength(3),
        );
      },
      '같은 간격 같은 거리 점: 급변·재가속 없음': () {
        final TrajectoryHeadSpeedReport report = _measureHeadSpeed(
          <(double, double, double)>[
            for (int index = 0; index <= 6; index++)
              (index * 0.2, 0.5, 0.9 - index * 0.1),
          ],
        );
        expect(report.speedsPixelsPerFrame, isNotEmpty);
        expect(report.hasViolation, isFalse);
      },
      '외삽 시작에서 갑자기 빨라짐: 이음매 급변 1건 이상': () {
        final TrajectoryHeadSpeedReport report = _measureHeadSpeed(
          <(double, double, double)>[
            (0, 0.5, 0.9),
            (0.3, 0.5, 0.89),
            (0.6, 0.5, 0.88),
            (0.7, 0.5, 0.6),
            (0.8, 0.5, 0.32),
          ],
          tailStartSeconds: 0.6,
        );
        expect(
          report.suddenChanges.map((HeadSpeedEvent event) => event.location),
          contains(HeadSpeedEventLocation.seam),
        );
      },
      '잡음 없는 원근 비행: 발사 직후 6이동 안 급변만 있고 판정 대상 0건': () {
        final TrajectoryHeadSpeedReport report = _measureHeadSpeed(
          _sampleCloseCameraFlight(),
        );
        expect(
          report.suddenChanges.map((HeadSpeedEvent event) => event.speedIndex),
          contains(TrajectoryHeadSpeedCheck.launchMoveCount - 1),
        );
        expect(report.hasViolation, isFalse);
      },
      '화면 위로 나갔다 다시 들어옴: 재진입 판정': () {
        final TrajectoryHeadSpeedReport report = _measureHeadSpeed(
          <(double, double, double)>[
            (0, 0.5, 0.8),
            (0.5, 0.5, 0.2),
            (1, 0.5, -0.2),
            (1.5, 0.5, 0.1),
            (2, 0.5, 0.4),
          ],
        );
        expect(report.offscreenFrameCount, greaterThan(0));
        expect(report.hasOffscreenReentry, isTrue);
      },
    },
  );
}
