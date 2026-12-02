import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_situation.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

const Duration _firstPointTime = Duration(milliseconds: 500);
const Duration _apexPointTime = Duration(seconds: 1);
const Duration _lastPointTime = Duration(milliseconds: 1500);

/// 점 3개(가운데가 가장 높은 점)를 찍은 상태까지
Future<FakeEditorPlayback> _pumpWithThreePoints(WidgetTester tester) async {
  final FakeEditorPlayback playback = await pumpEditorLayout(tester);
  final EditorNotifier editorNotifier = readEditorContainer(
    tester,
  ).read(editorProvider.notifier);
  editorNotifier.addOrReplacePoint(_firstPointTime, const Offset(0.2, 0.8));
  editorNotifier.addOrReplacePoint(_apexPointTime, const Offset(0.5, 0.2));
  editorNotifier.addOrReplacePoint(_lastPointTime, const Offset(0.8, 0.8));
  await tester.pumpAndSettle();
  return playback;
}

void main() {
  testWidgets('상황 ① 궤적 없음·정지: 안내 문구 + 점 찍기(주 버튼) 하나, 누르면 점 편집 상황', (
    WidgetTester tester,
  ) async {
    await pumpEditorLayout(tester);
    expect(find.textContaining('공이 맞는 장면에서 멈추고'), findsOneWidget);
    expect(find.text('점 찍기'), findsOneWidget);
    expect(find.text('이 타구로 이동'), findsNothing);

    await tester.tap(find.text('점 찍기'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(1));
    // 점 하나를 찍으면 바로 점 편집 상황
    expect(find.text('점 찍기'), findsNothing);
    expect(find.text('점 삭제'), findsOneWidget);
    expect(find.text('점 1 / 1 · 시작'), findsOneWidget);
  });

  testWidgets('상황 ① 재생 중: 점 찍기 버튼 없이 안내만', (WidgetTester tester) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);
    playback.isPlayingNotifier.value = true;
    await tester.pumpAndSettle();
    expect(find.text('점 찍기'), findsNothing);
    expect(find.text('멈추면 점을 찍을 수 있어요'), findsOneWidget);
    expect(find.text('재생 중'), findsOneWidget);
  });

  testWidgets('상황 ② 타구 선택: 이름 + 삭제·이 타구로 이동, 손잡이 탭 > 상황 ③', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await _pumpWithThreePoints(tester);
    await tester.tap(find.bySemanticsLabel('점 편집 끝'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedPointIndex, isNull);
    expect(find.text('타구 1 · 0:01'), findsOneWidget);
    expect(find.text('삭제'), findsOneWidget);
    expect(find.text('이 타구로 이동'), findsOneWidget);
    // 직접 찍은 타구는 자동 감지 결과가 없어 되돌리기 버튼 없음
    expect(find.text('자동으로 되돌리기'), findsNothing);
    expect(find.text('점 찍기'), findsNothing);

    await tester.tap(find.text('이 타구로 이동'));
    await tester.pumpAndSettle();
    expect(playback.positionNotifier.value, _firstPointTime);

    // 점 손잡이를 누르면 점 편집
    await tester.tapAt(findViewportPosition(tester, const Offset(0.5, 0.2)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedPointIndex, 1);
    expect(find.text('점 2 / 3 · 정점'), findsOneWidget);
    expect(find.text('이전 점'), findsOneWidget);
    expect(find.text('다음 점'), findsOneWidget);
    expect(find.text('점 삭제'), findsOneWidget);
  });

  testWidgets('상황 ② 삭제: 확인 없이 지워지고 상황 ①로 돌아감', (WidgetTester tester) async {
    await _pumpWithThreePoints(tester);
    await tester.tap(find.bySemanticsLabel('점 편집 끝'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, isEmpty);
    expect(find.text('점 찍기'), findsOneWidget);
  });

  testWidgets('상황 ③ 점 편집 중: 이전·다음 점으로 이동하며 상태 알림이 바뀜, 점 삭제', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await _pumpWithThreePoints(tester);
    // 마지막으로 찍은 점이 선택된 상태
    expect(find.text('점 3 / 3 · 끝'), findsOneWidget);

    await tester.tap(find.text('이전 점'));
    await tester.pumpAndSettle();
    expect(find.text('점 2 / 3 · 정점'), findsOneWidget);
    expect(playback.positionNotifier.value, _apexPointTime);

    await tester.tap(find.text('이전 점'));
    await tester.pumpAndSettle();
    expect(find.text('점 1 / 3 · 시작'), findsOneWidget);
    // 첫 점에서는 더 이전으로 가지 않음
    await tester.tap(find.text('이전 점'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedPointIndex, 0);

    await tester.tap(find.text('점 삭제'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(2));
    expect(find.text('이 타구로 이동'), findsOneWidget);
  });

  test('상황 판정: 후보 선택 > 점 편집 > 타구 선택 > 선택 안 함 > 궤적 없음', () {
    final BallFlight flight = BallFlight(
      points: const <TrajectoryPoint>[
        TrajectoryPoint(time: _firstPointTime, position: Offset(0.2, 0.8)),
      ],
    );
    final AutoTrackState candidateSelected = AutoTrackState(
      possibleShots: <AutoTrackCandidate>[
        createTestCandidate(2, isConfirmed: false),
      ],
      selectedPossibleIndex: 0,
    );
    EditorSituation resolve(
      EditorState editorState,
      AutoTrackState autoTrack,
    ) => resolveEditorSituation(
      editorState: editorState,
      autoTrackState: autoTrack,
    );

    expect(
      resolve(EditorState(), const AutoTrackState()),
      EditorSituation.noTrajectory,
    );
    expect(
      resolve(
        EditorState(flights: <BallFlight>[flight]),
        const AutoTrackState(),
      ),
      EditorSituation.noFlightSelected,
    );
    // 빈 타구를 골라 둔 상태는 궤적 없음과 같은 한 줄
    expect(
      resolve(
        EditorState(
          flights: <BallFlight>[BallFlight()],
          selectedFlightIndex: 0,
        ),
        const AutoTrackState(),
      ),
      EditorSituation.noTrajectory,
    );
    expect(
      resolve(
        EditorState(flights: <BallFlight>[flight], selectedFlightIndex: 0),
        const AutoTrackState(),
      ),
      EditorSituation.trajectorySelected,
    );
    final EditorState editingState = EditorState(
      flights: <BallFlight>[flight],
      selectedFlightIndex: 0,
      selectedPointIndex: 0,
    );
    expect(
      resolve(editingState, const AutoTrackState()),
      EditorSituation.editingPoint,
    );
    expect(
      resolve(editingState, candidateSelected),
      EditorSituation.candidateSelected,
    );
  });

  test('점 이동 보조: 양 끝 정지, 역할 이름', () {
    final List<TrajectoryPoint> points = <TrajectoryPoint>[
      const TrajectoryPoint(time: _firstPointTime, position: Offset(0.2, 0.8)),
      const TrajectoryPoint(time: _apexPointTime, position: Offset(0.5, 0.2)),
      const TrajectoryPoint(time: _lastPointTime, position: Offset(0.8, 0.8)),
    ];
    expect(PointNavigation.toSteppedIndex(0, -1, 3), 0);
    expect(PointNavigation.toSteppedIndex(2, 1, 3), 2);
    expect(PointNavigation.toRoleLabel(points, 0), '시작');
    expect(PointNavigation.toRoleLabel(points, 1), '정점');
    expect(PointNavigation.toRoleLabel(points, 2), '끝');
  });
}
