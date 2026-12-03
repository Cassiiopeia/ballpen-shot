import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

BallFlight _createFlight(int impactSeconds) => BallFlight(
  impactTime: Duration(seconds: impactSeconds),
  points: <TrajectoryPoint>[
    TrajectoryPoint(
      time: Duration(seconds: impactSeconds),
      position: const Offset(0.5, 0.8),
    ),
    TrajectoryPoint(
      time: Duration(seconds: impactSeconds, milliseconds: 500),
      position: const Offset(0.5, 0.4),
    ),
  ],
);

void main() {
  late ProviderContainer container;
  late EditorNotifier notifier;

  EditorState readState() => container.read(editorProvider);

  void resetFixture() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(editorProvider, (_, _) {});
    notifier = container.read(editorProvider.notifier);
  }

  testRows('타구 추가·삭제 표: 선택 타구에만 적용, 빈 타구, 되돌리기', <String, void Function()>{
    '첫 점을 찍으면 타구가 하나 생기고 선택됨': () {
      resetFixture();
      expect(readState().flights, isEmpty);
      notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
      expect(readState().flights, hasLength(1));
      expect(readState().selectedFlightIndex, 0);
      expect(readState().points, hasLength(1));
    },
    '타구 여러 개를 한 번에 추가하고 되돌리기 한 번으로 모두 취소': () {
      resetFixture();
      notifier.addFlights(<BallFlight>[_createFlight(5), _createFlight(2)]);
      expect(
        readState().flights.map(
          (BallFlight flight) => flight.impactTime!.inSeconds,
        ),
        <int>[2, 5],
      );
      // 추가한 첫 타구(5초)를 선택
      expect(readState().selectedFlightIndex, 1);
      notifier.undo();
      expect(readState().flights, isEmpty);
      expect(readState().canUndo, isFalse);
      notifier.redo();
      expect(readState().flights, hasLength(2));
    },
    '점 추가·이동·삭제는 선택한 타구에만 적용': () {
      resetFixture();
      notifier.addFlights(<BallFlight>[_createFlight(2), _createFlight(5)]);
      notifier.selectFlight(1);
      notifier.addOrReplacePoint(
        const Duration(seconds: 6),
        const Offset(0.6, 0.6),
      );
      expect(readState().flights[0].points, hasLength(2));
      expect(readState().flights[1].points, hasLength(3));
      notifier.movePoint(0, const Offset(0.1, 0.9));
      expect(
        readState().flights[1].points.first.position,
        const Offset(0.1, 0.9),
      );
      expect(
        readState().flights[0].points.first.position,
        const Offset(0.5, 0.8),
      );
      notifier.removePoint(2);
      expect(readState().flights[1].points, hasLength(2));
    },
    '이미 찍은 타구는 그대로 두고 추가 (덮어쓰지 않음), 빈 타구는 버림': () {
      resetFixture();
      notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
      notifier.addEmptyFlight();
      expect(readState().flights, hasLength(2));
      notifier.addFlights(<BallFlight>[_createFlight(3)]);
      expect(readState().flights, hasLength(2));
      expect(
        readState().flights.first.points.single.position,
        const Offset(0.2, 0.2),
      );
      expect(
        readState().selectedFlight!.impactTime,
        const Duration(seconds: 3),
      );
    },
    '빈 타구를 추가하면 이후 찍는 점이 새 타구에 들어감': () {
      resetFixture();
      notifier.addFlights(<BallFlight>[_createFlight(2)]);
      notifier.addEmptyFlight();
      expect(readState().selectedFlightIndex, 1);
      expect(readState().points, isEmpty);
      // 빈 타구가 선택된 상태에서는 또 만들지 않음
      notifier.addEmptyFlight();
      expect(readState().flights, hasLength(2));
      notifier.addOrReplacePoint(
        const Duration(seconds: 9),
        const Offset(0.3, 0.3),
      );
      expect(readState().flights[1].points, hasLength(1));
      expect(readState().flights[0].points, hasLength(2));
    },
    '선택한 타구 삭제와 되돌리기': () {
      resetFixture();
      notifier.addFlights(<BallFlight>[_createFlight(2), _createFlight(5)]);
      notifier.selectFlight(1);
      notifier.removeSelectedFlight();
      expect(readState().flights.single.impactTime, const Duration(seconds: 2));
      // 지운 뒤에는 아무것도 선택하지 않음
      expect(readState().selectedFlightIndex, isNull);
      notifier.selectFlight(0);
      notifier.removeSelectedFlight();
      expect(readState().flights, isEmpty);
      expect(readState().selectedFlightIndex, isNull);
      notifier.undo();
      notifier.undo();
      expect(readState().flights, hasLength(2));
      // 되돌리면 지운 타구가 다시 선택됨
      expect(readState().selectedFlightIndex, 1);
    },
    '저장할 내용에는 점이 있는 타구만 들어가고, 타구가 바뀌면 변경으로 봄': () {
      resetFixture();
      expect(readState().hasUnsavedChanges, isFalse);
      notifier.addEmptyFlight();
      expect(readState().currentContent.flights, isEmpty);
      expect(readState().hasUnsavedChanges, isFalse);
      notifier.addFlights(<BallFlight>[_createFlight(2)]);
      expect(readState().currentContent.flights, hasLength(1));
      expect(readState().hasUnsavedChanges, isTrue);
    },
  });
}
