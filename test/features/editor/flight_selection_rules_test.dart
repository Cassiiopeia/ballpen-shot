import 'package:ballpen_shot/core/format/korean_object_particle.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/canvas_empty_space_action.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_timeline_markers.dart';
import 'package:ballpen_shot/features/editor/application/flight_hit_test.dart';
import 'package:ballpen_shot/features/editor/application/flight_numbering.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

BallFlight _createFlight(int impactSeconds, {double y = 0.8}) => BallFlight(
  impactTime: Duration(seconds: impactSeconds),
  points: <TrajectoryPoint>[
    TrajectoryPoint(
      time: Duration(seconds: impactSeconds),
      position: Offset(0.2, y),
    ),
    TrajectoryPoint(
      time: Duration(seconds: impactSeconds, milliseconds: 500),
      position: Offset(0.8, y),
    ),
  ],
);

void main() {
  group('FlightHitTest: 곡선과 터치 위치 거리', () {
    const List<Offset> horizontalLine = <Offset>[
      Offset(0, 100),
      Offset(200, 100),
    ];

    test('꺾은선까지 최단 거리, 표본 1개는 점 거리, 비면 무한대', () {
      expect(
        FlightHitTest.distanceToPolyline(horizontalLine, const Offset(50, 120)),
        20,
      );
      // 끝점 바깥은 끝점까지 거리
      expect(
        FlightHitTest.distanceToPolyline(
          horizontalLine,
          const Offset(230, 140),
        ),
        50,
      );
      expect(
        FlightHitTest.distanceToPolyline(const <Offset>[
          Offset(10, 10),
        ], const Offset(13, 14)),
        5,
      );
      expect(
        FlightHitTest.distanceToPolyline(const <Offset>[], Offset.zero),
        double.infinity,
      );
    });

    test('반경 안에서 가장 가까운 선 번호, 반경 밖이면 null, 같은 거리면 앞 번호', () {
      const List<Offset> lowerLine = <Offset>[Offset(0, 130), Offset(200, 130)];
      int? findAt(double y) => FlightHitTest.findNearestPolylineIndex(
        polylines: <List<Offset>>[horizontalLine, lowerLine],
        position: Offset(100, y),
        hitRadius: 24,
      );
      expect(findAt(105), 0);
      expect(findAt(125), 1);
      expect(findAt(115), 0);
      expect(findAt(60), isNull);
    });
  });

  group('빈 곳 누르기 규칙', () {
    final BallFlight flight = _createFlight(1);
    EditorState build({List<BallFlight>? flights, int? selectedFlightIndex}) =>
        EditorState(
          flights: flights ?? <BallFlight>[flight],
          selectedFlightIndex: selectedFlightIndex,
        );

    test('짧게: 점 있는 타구 선택 중 > 해제, 타구 없음·빈 타구 선택 중 > 점 추가, 선택 없음 > 없음', () {
      expect(
        CanvasEmptySpaceAction.resolveTap(build(selectedFlightIndex: 0)),
        CanvasEmptySpaceAction.deselectFlight,
      );
      expect(
        CanvasEmptySpaceAction.resolveTap(EditorState()),
        CanvasEmptySpaceAction.addPoint,
      );
      expect(
        CanvasEmptySpaceAction.resolveTap(
          build(flights: <BallFlight>[BallFlight()], selectedFlightIndex: 0),
        ),
        CanvasEmptySpaceAction.addPoint,
      );
      expect(
        CanvasEmptySpaceAction.resolveTap(build()),
        CanvasEmptySpaceAction.none,
      );
    });

    test('오래: 선택한 타구에 점 추가, 선택 없고 타구 있음 > 없음 (해제는 하지 않음)', () {
      expect(
        CanvasEmptySpaceAction.resolveLongPress(build(selectedFlightIndex: 0)),
        CanvasEmptySpaceAction.addPoint,
      );
      expect(
        CanvasEmptySpaceAction.resolveLongPress(build()),
        CanvasEmptySpaceAction.none,
      );
    });
  });

  group('문구', () {
    test('목적격 조사: 읽는 소리의 받침 기준', () {
      const Map<int, String> expectedParticles = <int, String>{
        1: '을',
        2: '를',
        3: '을',
        4: '를',
        5: '를',
        6: '을',
        7: '을',
        8: '을',
        9: '를',
        10: '을',
        12: '를',
      };
      expectedParticles.forEach((int number, String particle) {
        expect(
          KoreanObjectParticle.afterNumber(number),
          particle,
          reason: '$number',
        );
      });
    });

    test('초 단위 시각: 12.88초 > 0:13, 59.6초 > 1:00', () {
      expect(
        PlaybackTimeFormatter.formatWholeSeconds(
          const Duration(milliseconds: 12880),
        ),
        '0:13',
      );
      expect(
        PlaybackTimeFormatter.formatWholeSeconds(
          const Duration(milliseconds: 59600),
        ),
        '1:00',
      );
    });
  });

  test('타구 번호: 눈금 번호와 같음 (빈 타구는 번호 없음)', () {
    final List<BallFlight> flights = <BallFlight>[
      _createFlight(1),
      _createFlight(3),
      BallFlight(),
    ];
    expect(FlightNumbering.numberOf(flights, 0), 1);
    expect(FlightNumbering.numberOf(flights, 1), 2);
    expect(FlightNumbering.numberOf(flights, 2), isNull);
    expect(FlightNumbering.toName(2), '타구 2');
    final EditorTimelineMarkers markers = EditorTimelineMarkers.from(
      editorState: EditorState(flights: flights),
      autoTrackState: const AutoTrackState(),
    );
    expect(markers.flightNumberLabels, <String>['1', '2']);
  });

  group('EditorNotifier 선택·자동 되돌리기', () {
    late ProviderContainer container;
    late EditorNotifier notifier;

    EditorState readState() => container.read(editorProvider);

    setUp(() {
      container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(editorProvider, (_, _) {});
      notifier = container.read(editorProvider.notifier);
    });

    test('선택 해제: selectFlight(null)은 타구와 점 선택을 모두 비움', () {
      notifier.addFlights(<BallFlight>[_createFlight(1)]);
      notifier.selectPoint(0);
      notifier.selectFlight(null);
      expect(readState().selectedFlightIndex, isNull);
      expect(readState().selectedPointIndex, isNull);
    });

    test('선택 없이 점을 찍으면 기존 타구는 그대로 두고 새 타구가 생김', () {
      notifier.addFlights(<BallFlight>[
        _createFlight(1),
      ], shouldSelectAdded: false);
      notifier.addOrReplacePoint(
        const Duration(seconds: 5),
        const Offset(0.5, 0.5),
      );
      expect(readState().flights, hasLength(2));
      expect(readState().flights.first.points, hasLength(2));
      expect(readState().selectedFlightIndex, 1);
    });

    test('자동 결과로 복원: 자동 감지 타구만, 바뀐 뒤에만, 되돌리기 한 번으로 취소', () {
      final BallFlight autoFlight = _createFlight(2);
      notifier.addFlights(<BallFlight>[autoFlight]);
      expect(notifier.autoBaseline.of(readState().selectedFlight!), isNotNull);
      expect(
        notifier.autoBaseline.isEdited(readState().selectedFlight!),
        isFalse,
      );

      // 바뀌지 않았으면 되돌리기 기록도 만들지 않음
      final bool canUndoBefore = readState().canUndo;
      notifier.restoreSelectedFlightToAuto();
      expect(readState().canUndo, canUndoBefore);

      notifier.removePoint(0);
      expect(readState().points, hasLength(1));
      expect(
        notifier.autoBaseline.isEdited(readState().selectedFlight!),
        isTrue,
      );
      notifier.restoreSelectedFlightToAuto();
      expect(readState().points, autoFlight.points);
      notifier.undo();
      expect(readState().points, hasLength(1));
    });

    test('직접 찍은 타구에는 자동 결과가 없음', () {
      notifier.addOrReplacePoint(Duration.zero, const Offset(0.5, 0.5));
      expect(notifier.autoBaseline.of(readState().selectedFlight!), isNull);
      notifier.restoreSelectedFlightToAuto();
      expect(readState().points, hasLength(1));
    });
  });

  group('EditorNoticeNotifier', () {
    late MemoryAppPreferenceStore store;
    late ProviderContainer container;

    setUp(() {
      store = MemoryAppPreferenceStore();
      container = ProviderContainer(
        overrides: [appPreferenceStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      container.listen(editorNoticeProvider, (_, _) {});
      container.listen(editorProvider, (_, _) {});
    });

    test('선 누르기 안내는 처음 한 번만, 저장해 두어 다시 열어도 안 뜸', () async {
      final EditorNoticeNotifier notifier = container.read(
        editorNoticeProvider.notifier,
      );
      await notifier.showFlightTapHintOnce();
      expect(
        container.read(editorNoticeProvider)?.message,
        '선을 눌러 고르고 지울 수 있어요',
      );
      expect(container.read(editorNoticeProvider)?.isUndoable, isFalse);
      expect(
        await store.readBool(EditorNoticeNotifier.flightTapHintPreferenceKey),
        isTrue,
      );

      notifier.dismiss();
      await notifier.showFlightTapHintOnce();
      expect(container.read(editorNoticeProvider), isNull);

      // 다른 편집 화면(새 컨테이너)에서도 같은 저장값을 보고 안 띄움
      final ProviderContainer reopened = ProviderContainer(
        overrides: [appPreferenceStoreProvider.overrideWithValue(store)],
      );
      addTearDown(reopened.dispose);
      reopened.listen(editorNoticeProvider, (_, _) {});
      await reopened
          .read(editorNoticeProvider.notifier)
          .showFlightTapHintOnce();
      expect(reopened.read(editorNoticeProvider), isNull);
    });

    test('지움 알림은 다른 편집이 생기면 내려가고, 되돌리기는 지운 것을 복구', () {
      final EditorNotifier editorNotifier = container.read(
        editorProvider.notifier,
      );
      final EditorNoticeNotifier noticeNotifier = container.read(
        editorNoticeProvider.notifier,
      );
      editorNotifier.addFlights(<BallFlight>[
        _createFlight(1),
        _createFlight(3),
      ]);
      editorNotifier.removeSelectedFlight();
      noticeNotifier.showRemoved('타구 1을 삭제했어요');
      expect(container.read(editorNoticeProvider)?.isUndoable, isTrue);

      noticeNotifier.undoRemoval();
      expect(container.read(editorProvider).flights, hasLength(2));
      expect(container.read(editorNoticeProvider), isNull);

      editorNotifier.removeSelectedFlight();
      noticeNotifier.showRemoved('타구 1을 삭제했어요');
      // 지운 뒤 다른 편집(점 추가) > 알림 내림
      editorNotifier.addOrReplacePoint(
        const Duration(seconds: 9),
        const Offset(0.5, 0.5),
      );
      expect(container.read(editorNoticeProvider), isNull);
    });
  });
}
