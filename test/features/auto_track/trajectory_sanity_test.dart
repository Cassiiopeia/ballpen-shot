import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

// 합성 물리 경로: 오른쪽으로 천천히 흐르며 위로 올라갔다 내려옴 (정점 1회)
TimedScreenPoint physicsPoint(double timeSeconds) => (
  timeSeconds: timeSeconds,
  x: 0.5 + 0.02 * timeSeconds,
  y: 0.8 - 0.9 * timeSeconds + 0.45 * timeSeconds * timeSeconds,
);

TimedScreenPoint? physicsPointAt(double timeSeconds) =>
    timeSeconds < 0 ? null : physicsPoint(timeSeconds);

// 시작 0, 관측 3점(0.03, 0.06, 0.1초), 물리 2점(0.4, 0.8초)
List<TimedScreenPoint> normalDraft() => <TimedScreenPoint>[
  for (final double time in <double>[0, 0.03, 0.06, 0.1, 0.4, 0.8])
    physicsPoint(time),
];

TrajectorySanityReport check(
  List<TimedScreenPoint> draft, {
  TimedScreenPoint? physicsStartPoint,
}) => TrajectorySanityChecker.check(
  draft: draft,
  observedCount: 3,
  ballDiameterPixels: 10,
  frameWidth: 360,
  frameHeight: 640,
  physicsPointAt: physicsPointAt,
  physicsStartPoint: physicsStartPoint ?? physicsPoint(0),
);

void main() {
  testRows('궤적 검사 보정 표: 정상은 그대로, 튄 점·들쭉날쭉·시간 역행은 보정', <String, void Function()>{
    '정상 궤적은 점과 순서가 그대로이고 이상·강등 없음': () {
      final List<TimedScreenPoint> draft = normalDraft();
      final TrajectorySanityReport report = check(draft);
      expect(report.hasIssue, isFalse);
      expect(report.isDemoted, isFalse);
      expect(report.correctedPointCount, 0);
      expect(report.points, draft);
    },
    '관측 점 하나가 옆으로 튀면 물리 모델 점으로 보정': () {
      final List<TimedScreenPoint> draft = normalDraft();
      final TimedScreenPoint original = draft[2];
      draft[2] = (timeSeconds: original.timeSeconds, x: 0.9, y: original.y);
      final TrajectorySanityReport report = check(draft);
      expect(report.hasIssue, isTrue);
      expect(report.isDemoted, isFalse);
      expect(report.correctedPointCount, greaterThanOrEqualTo(1));
      expect(report.points.length, draft.length);
      expect(report.points[2].x, closeTo(original.x, 1e-9));
      expect(
        report.correctionNotes.any(
          (String note) => note.startsWith('replaced'),
        ),
        isTrue,
      );
    },
    '점이 들쭉날쭉(위아래 여러 번 전환)이면 보정': () {
      final List<TimedScreenPoint> draft = normalDraft();
      // 올라가던 중간 점을 아래로 크게 떨어뜨림: 위 > 아래 > 위 전환
      draft[2] = (
        timeSeconds: draft[2].timeSeconds,
        x: draft[2].x,
        y: draft[2].y + 0.1,
      );
      final TrajectorySanityReport report = check(draft);
      expect(report.hasIssue, isTrue);
      expect(report.isDemoted, isFalse);
      expect(report.points[2].y, closeTo(physicsPoint(0.06).y, 1e-9));
    },
    '시간이 거꾸로 가는 점은 제외': () {
      final List<TimedScreenPoint> draft = normalDraft();
      draft[2] = (
        timeSeconds: draft[1].timeSeconds - 0.01,
        x: draft[2].x,
        y: draft[2].y,
      );
      final TrajectorySanityReport report = check(draft);
      expect(report.hasIssue, isTrue);
      expect(report.isDemoted, isFalse);
      expect(report.points.length, draft.length - 1);
      for (int index = 1; index < report.points.length; index++) {
        expect(
          report.points[index].timeSeconds,
          greaterThan(report.points[index - 1].timeSeconds),
        );
      }
    },
  });

  testRows('궤적 검사 강등 표: 시작 위치·옆으로 휨·점 부족은 확정 불가', <String, void Function()>{
    '시작점이 공에서 멀면(물리 모델 시작 위치 불일치) 보정 불가라 강등': () {
      final TrajectorySanityReport report = check(
        normalDraft(),
        physicsStartPoint: (timeSeconds: 0, x: 0.8, y: 0.8),
      );
      expect(report.isDemoted, isTrue);
      expect(report.demotionReason, contains('start far from ball'));
      expect(report.points, isEmpty);
    },
    '물리 모델 점 자체가 옆으로 크게 휘면 보정 후에도 이상이라 강등': () {
      TimedScreenPoint? bentPhysicsAt(double timeSeconds) => timeSeconds < 0
          ? null
          : (
              timeSeconds: timeSeconds,
              x: 0.5 + 1.2 * timeSeconds,
              y: physicsPoint(timeSeconds).y,
            );
      final List<TimedScreenPoint> draft = <TimedScreenPoint>[
        for (final double time in <double>[0, 0.03, 0.06, 0.1, 0.4, 0.8])
          bentPhysicsAt(time)!,
      ];
      final TrajectorySanityReport report = TrajectorySanityChecker.check(
        draft: draft,
        observedCount: 3,
        ballDiameterPixels: 10,
        frameWidth: 360,
        frameHeight: 640,
        physicsPointAt: bentPhysicsAt,
        physicsStartPoint: bentPhysicsAt(0),
      );
      expect(report.isDemoted, isTrue);
      expect(report.demotionReason, contains('lateral deviation'));
    },
    '보정할 수 있는 물리 점이 없으면 점이 모자라 강등': () {
      final List<TimedScreenPoint> draft = <TimedScreenPoint>[
        physicsPoint(0),
        (timeSeconds: 0.05, x: 0.98, y: 0.2),
      ];
      final TrajectorySanityReport report = TrajectorySanityChecker.check(
        draft: draft,
        observedCount: 1,
        ballDiameterPixels: 10,
        frameWidth: 360,
        frameHeight: 640,
        physicsPointAt: (double timeSeconds) => null,
        physicsStartPoint: physicsPoint(0),
      );
      expect(report.isDemoted, isTrue);
      expect(report.demotionReason, contains('too few points'));
    },
  });
}
