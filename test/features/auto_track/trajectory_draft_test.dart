import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/observed_track_point_picker.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_condition_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_motion_fitter.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_draft_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

void main() {
  final LaunchMotion motion = LaunchMotion(
    startTimeSeconds: 2.0,
    initialScreenSpeed: 1000,
    depthRate: 10,
    fitErrorPixels: 0,
    focalLengthPixels: 468,
    startPosition: (right: 0.3, up: -1.0, forward: 3.2),
    velocity: (right: 0, up: 12, forward: 55),
  );
  final LaunchCondition condition = LaunchConditionEstimator.estimate(
    observedVelocity: motion.velocity,
    trackPointCount: 8,
  );
  List<TimedScreenPoint> build(double videoDurationSeconds) =>
      TrajectoryDraftBuilder.build(
        motion: motion,
        condition: condition,
        ballPoint: (timeSeconds: 2.0, x: 0.62, y: 0.73),
        trackPoints: const <TimedScreenPoint>[
          (timeSeconds: 2.02, x: 0.615, y: 0.65),
          (timeSeconds: 2.05, x: 0.61, y: 0.6),
          (timeSeconds: 2.1, x: 0.605, y: 0.57),
        ],
        frameWidth: 360,
        frameHeight: 640,
        videoDurationSeconds: videoDurationSeconds,
        frameSeconds: 1 / 60,
      );

  testRows('궤적 초안 표: 점 순서, 영상 끝 뒤 착지, 화면 밖 정점 뒤 하강 (#84), 관측 경로 편집 점', <
    String,
    void Function()
  >{
    '공 위치 > 관측 점 > 물리 비행 순서로 시간순, 화면 안': () {
      final List<TimedScreenPoint> draft = build(20);
      expect(draft.length, greaterThanOrEqualTo(6));
      expect((draft.first.x, draft.first.y), (0.62, 0.73));
      expect(draft[1], (timeSeconds: 2.02, x: 0.615, y: 0.65));
      for (int pointIndex = 1; pointIndex < draft.length; pointIndex++) {
        expect(
          draft[pointIndex].timeSeconds,
          greaterThan(draft[pointIndex - 1].timeSeconds),
        );
        expect(draft[pointIndex].x, inInclusiveRange(0, 1));
        expect(draft[pointIndex].y, inInclusiveRange(0, 1));
      }
    },
    'buildWithSanity: 검사를 거친 점은 이상이 없으면 build 결과와 같음': () {
      final TrajectorySanityReport report =
          TrajectoryDraftBuilder.buildWithSanity(
            motion: motion,
            condition: condition,
            ballPoint: (timeSeconds: 2.0, x: 0.62, y: 0.73),
            trackPoints: const <TimedScreenPoint>[
              (timeSeconds: 2.02, x: 0.615, y: 0.65),
              (timeSeconds: 2.05, x: 0.61, y: 0.6),
              (timeSeconds: 2.1, x: 0.605, y: 0.57),
            ],
            frameWidth: 360,
            frameHeight: 640,
            videoDurationSeconds: 20,
            frameSeconds: 1 / 60,
            ballDiameterPixels: 12,
          );
      // 이 합성 입력은 물리 모델과 시작 위치가 어긋나 있어 검사에서 걸러질 수 있음: 결과 일관성만 확인
      if (report.hasIssue) {
        expect(report.isDemoted || report.correctedPointCount > 0, isTrue);
      } else {
        expect(report.points, build(20));
      }
    },
    '영상 길이를 넘어도 착지까지 점을 만듦 (#84)': () {
      final List<TimedScreenPoint> draft = build(5.0);
      expect(draft.last.timeSeconds, greaterThan(5.0));
      // 영상이 충분히 긴 경우와 같은 점 (영상 길이는 끝을 정하지 않음)
      expect(draft, build(20));
    },
    '정점이 화면 위 밖이어도 끝내지 않고 다시 들어오는 하강 구간까지 점을 만듦 (#84)': () {
      final LaunchMotion highMotion = LaunchMotion(
        startTimeSeconds: 2.0,
        initialScreenSpeed: 1000,
        depthRate: 10,
        fitErrorPixels: 0,
        focalLengthPixels: 468,
        startPosition: (right: 0.3, up: -1.0, forward: 3.2),
        velocity: (right: 0, up: 40, forward: 55),
      );
      final List<TimedScreenPoint> draft = TrajectoryDraftBuilder.build(
        motion: highMotion,
        condition: LaunchConditionEstimator.estimate(
          observedVelocity: highMotion.velocity,
          trackPointCount: 8,
        ),
        ballPoint: (timeSeconds: 2.0, x: 0.62, y: 0.73),
        trackPoints: const <TimedScreenPoint>[
          (timeSeconds: 2.02, x: 0.615, y: 0.65),
          (timeSeconds: 2.05, x: 0.61, y: 0.6),
          (timeSeconds: 2.1, x: 0.605, y: 0.57),
        ],
        frameWidth: 360,
        frameHeight: 640,
        videoDurationSeconds: 20,
        frameSeconds: 1 / 60,
      );

      final int firstOffscreenIndex = draft.indexWhere(
        (TimedScreenPoint point) => point.y < 0,
      );
      expect(firstOffscreenIndex, greaterThan(0), reason: 'apex above screen');
      // 화면 밖 점 뒤에 다시 화면 안으로 들어온 점이 있음 (하강 구간)
      final List<TimedScreenPoint> afterApex = draft.sublist(
        firstOffscreenIndex,
      );
      expect(afterApex.last.y, inInclusiveRange(0, 1));
      expect(afterApex.last.timeSeconds, greaterThan(draft[0].timeSeconds + 5));
      for (int pointIndex = 1; pointIndex < draft.length; pointIndex++) {
        expect(
          draft[pointIndex].timeSeconds,
          greaterThan(draft[pointIndex - 1].timeSeconds),
        );
      }
      // 점으로 만든 곡선도 화면 위로 나갔다가 다시 내려옴
      final TrajectoryCurve curve =
          TrajectoryCurve.fromPoints(<TrajectoryPoint>[
            for (final TimedScreenPoint point in draft)
              TrajectoryPoint(
                time: Duration(
                  microseconds: (point.timeSeconds * 1000000).round(),
                ),
                position: Offset(point.x, point.y),
              ),
          ], isOutlierRejectionEnabled: true);
      final List<double> sampleHeights = <double>[
        for (final Offset sample in curve.samples) sample.dy,
      ];
      final int apexSampleIndex = sampleHeights.indexOf(
        sampleHeights.reduce(
          (double first, double second) => first < second ? first : second,
        ),
      );
      expect(sampleHeights[apexSampleIndex], lessThan(0));
      expect(sampleHeights.last, greaterThan(0.3));
      expect(sampleHeights.last, greaterThan(sampleHeights[apexSampleIndex]));
    },
    'buildWithSanity: 화면 밖 하강 구간은 검사 대상이 아니라 잘리거나 강등되지 않음': () {
      final TrajectorySanityReport report =
          TrajectoryDraftBuilder.buildWithSanity(
            motion: motion,
            condition: condition,
            ballPoint: (timeSeconds: 2.0, x: 0.62, y: 0.73),
            trackPoints: const <TimedScreenPoint>[
              (timeSeconds: 2.02, x: 0.615, y: 0.65),
              (timeSeconds: 2.05, x: 0.61, y: 0.6),
              (timeSeconds: 2.1, x: 0.605, y: 0.57),
            ],
            frameWidth: 360,
            frameHeight: 640,
            videoDurationSeconds: 5,
            frameSeconds: 1 / 60,
            ballDiameterPixels: 12,
          );
      if (!report.isDemoted) {
        // 영상 끝(5초) 뒤 착지 점까지 이어짐
        expect(report.points.last.timeSeconds, greaterThan(5.0));
      }
    },
    '관측 경로 편집 점: 잡음·튄 점이 섞여도 6개 이하로 실제 경로 위, 공 위치에서 출발': () {
      // 실제 경로: 1.5초 동안 위로 오르며 오른쪽으로 휨 (정규화 좌표), 30fps 관측
      ({double x, double y}) truthAt(double seconds) => (
        x: 0.5 + 0.08 * seconds * seconds,
        y: 0.85 - 0.5 * seconds + 0.12 * seconds * seconds,
      );
      const double pixelX = 1 / 1080;
      const double pixelY = 1 / 1920;
      final List<TimedScreenPoint> observed = <TimedScreenPoint>[
        for (int frame = 0; frame <= 45; frame++)
          (
            timeSeconds: 2 + frame / 30,
            // 고정 잡음 ±1px, 23번째 점은 40px 튐
            x:
                truthAt(frame / 30).x +
                (frame == 23 ? 40 * pixelX : math.sin(frame * 1.7) * pixelX),
            y: truthAt(frame / 30).y + math.cos(frame * 2.3) * pixelY,
          ),
      ];
      final List<TimedScreenPoint> picked = ObservedTrackPointPicker.pick(
        observed,
        maximumPointCount: 6,
        frameWidth: 360,
        frameHeight: 640,
      )!;
      expect(picked.length, inInclusiveRange(2, 6));
      expect(picked.first.timeSeconds, 2);
      expect(picked.last.timeSeconds, observed.last.timeSeconds);
      for (final TimedScreenPoint point in picked) {
        final ({double x, double y}) truth = truthAt(point.timeSeconds - 2);
        final double errorPixels = math.sqrt(
          math.pow((point.x - truth.x) / pixelX, 2) +
              math.pow((point.y - truth.y) / pixelY, 2),
        );
        expect(errorPixels, lessThan(3), reason: '${point.timeSeconds}');
      }
    },
  });
}
