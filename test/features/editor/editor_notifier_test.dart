import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

void main() {
  late ProviderContainer container;
  late EditorNotifier notifier;

  EditorState readState() => container.read(editorProvider);

  void resetFixture() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    // autoDispose 유지용 구독
    container.listen(editorProvider, (_, _) {});
    notifier = container.read(editorProvider.notifier);
  }

  testRows('되돌리기·다시 실행 표: 점 추가·이동·삭제, 스타일, 단계 상한', <String, void Function()>{
    '점을 시간순으로 정렬해 추가한다': () {
      resetFixture();
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 500),
        const Offset(0.5, 0.5),
      );
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 100),
        const Offset(0.1, 0.9),
      );

      expect(readState().points.map((point) => point.time.inMilliseconds), [
        100,
        500,
      ]);
      expect(readState().selectedPointIndex, 0);
      expect(readState().curve.isEmpty, isFalse);
    },
    '같은 시각에 다시 찍으면 위치만 바꾼다': () {
      resetFixture();
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 100),
        const Offset(0.1, 0.1),
      );
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 104),
        const Offset(0.4, 0.4),
      );

      expect(readState().points, hasLength(1));
      expect(readState().points.single.position, const Offset(0.4, 0.4));
    },
    '화면 밖 좌표는 0..1로 가둔다': () {
      resetFixture();
      notifier.addOrReplacePoint(Duration.zero, const Offset(-0.2, 1.4));
      expect(readState().points.single.position, const Offset(0, 1));
    },
    '드래그 한 번은 되돌리기 한 번으로 돌아간다': () {
      resetFixture();
      notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
      notifier.beginPointDrag(0);
      notifier.movePoint(0, const Offset(0.3, 0.3));
      notifier.movePoint(0, const Offset(0.6, 0.6));

      expect(readState().points.single.position, const Offset(0.6, 0.6));
      notifier.undo();
      expect(readState().points.single.position, const Offset(0.2, 0.2));
    },
    '외삽 착지 끌기(#249): 꼬리만 시간 제곱으로 휘고 관측 점·시각은 그대로, 되돌리기 한 번': () {
      resetFixture();
      // 관측 0~1초, 외삽 꼬리 1~3초 (마지막 점이 착지)
      final List<TrajectoryPoint> points = <TrajectoryPoint>[
        for (int step = 0; step <= 6; step++)
          TrajectoryPoint(
            time: Duration(milliseconds: step * 500),
            position: Offset(0.2 + step * 0.05, 0.6 - step * 0.02),
          ),
      ];
      notifier.addFlights(<BallFlight>[
        BallFlight(
          points: points,
          impactTime: Duration.zero,
          isObservedTrack: true,
          extrapolatedTail: const TrajectoryExtrapolatedTail(
            start: Duration(seconds: 1),
            isLandingReached: true,
          ),
        ),
      ]);
      final BallFlight original = readState().selectedFlight!;
      expect(original.extrapolatedLandingIndex, 6);
      expect(original.hasPointHandle(4), isFalse);
      notifier.beginPointDrag(6);
      notifier.movePoint(6, const Offset(0.5, 0.7));
      notifier.movePoint(6, const Offset(0.5, 0.8));

      final BallFlight moved = readState().selectedFlight!;
      expect(moved.points.take(3), original.points.take(3));
      expect(
        moved.points.map((point) => point.time),
        points.map((point) => point.time),
      );
      expect(moved.points.last.position.dx, closeTo(0.5, 1e-9));
      expect(moved.points.last.position.dy, closeTo(0.8, 1e-9));
      // 꼬리 가운데(진행 1/2)는 착지 이동량의 1/4
      final double landingShiftY = 0.8 - points.last.position.dy;
      expect(
        moved.points[4].position.dy - points[4].position.dy,
        closeTo(landingShiftY / 4, 1e-9),
      );
      expect(moved.extrapolatedTail!.isLandingMoved, isTrue);
      notifier.undo();
      expect(readState().selectedFlight, original);
    },
    '삭제와 되돌리기, 다시 실행': () {
      resetFixture();
      notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
      notifier.removePoint(0);
      expect(readState().points, isEmpty);

      notifier.undo();
      expect(readState().points, hasLength(1));
      expect(readState().canRedo, isTrue);

      notifier.redo();
      expect(readState().points, isEmpty);
      expect(readState().canRedo, isFalse);
    },
    '스타일을 직접 바꾸면 프리셋 선택이 풀리고 되돌리면 복원된다': () {
      resetFixture();
      notifier.updateStyle((style) => style.copyWith(thickness: 5));
      expect(readState().selectedPresetId, isNull);
      expect(readState().style.thickness, 5);

      notifier.undo();
      expect(readState().selectedPresetId, trajectoryPresets.first.id);
    },
    '되돌리기는 최대 단계까지만 보관한다': () {
      resetFixture();
      for (
        var count = 0;
        count < EditorNotifier.maximumUndoDepth + 10;
        count++
      ) {
        notifier.addOrReplacePoint(
          Duration(milliseconds: count * 100),
          const Offset(0.5, 0.5),
        );
      }
      var undoCount = 0;
      while (readState().canUndo) {
        notifier.undo();
        undoCount++;
      }
      expect(undoCount, EditorNotifier.maximumUndoDepth);
    },
  });
}
