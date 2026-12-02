import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_canvas_gesture_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_painter.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_opacity.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

// 두 타구의 가로 직선이 화면에서 떨어진 거리 (둘 다 손가락 반경 24 안)
const double _flightSeparationPixels = 16;
const double _firstFlightY = 0.5;

/// 직선 타구: 임팩트 시각(자동 감지), 정규화 y 높이
BallFlight _createLineFlight(int impactSeconds, double normalizedY) =>
    BallFlight(
      impactTime: Duration(seconds: impactSeconds),
      points: <TrajectoryPoint>[
        TrajectoryPoint(
          time: Duration(seconds: impactSeconds),
          position: Offset(0.2, normalizedY),
        ),
        TrajectoryPoint(
          time: Duration(seconds: impactSeconds, milliseconds: 500),
          position: Offset(0.8, normalizedY),
        ),
      ],
    );

/// 타구 2개를 선택하지 않은 상태로 띄움 (타구 1은 y 0.5, 타구 2는 화면에서 16 아래)
Future<FakeEditorPlayback> _pumpTwoFlights(
  WidgetTester tester, {
  Size screenSize = const Size(375, 667),
}) async {
  final FakeEditorPlayback playback = await pumpEditorLayout(
    tester,
    screenSize: screenSize,
    overrides: [
      appPreferenceStoreProvider.overrideWithValue(MemoryAppPreferenceStore()),
    ],
  );
  final Rect viewportRect = tester.getRect(
    find.byType(EditorCanvasGestureLayer),
  );
  readEditorContainer(
    tester,
  ).read(editorProvider.notifier).addFlights(<BallFlight>[
    _createLineFlight(1, _firstFlightY),
    _createLineFlight(
      3,
      _firstFlightY + _flightSeparationPixels / viewportRect.height,
    ),
  ], shouldSelectAdded: false);
  await tester.pumpAndSettle();
  return playback;
}

/// 첫 타구 선 위 (가로 가운데)
Offset _findFirstFlightPosition(WidgetTester tester) =>
    findViewportPosition(tester, const Offset(0.5, _firstFlightY));

Future<void> _tapFirstFlight(WidgetTester tester) async {
  await tester.tapAt(_findFirstFlightPosition(tester));
  await tester.pumpAndSettle();
}

/// 점 손잡이 층이 그리는 점 목록
List<TrajectoryPoint> _readHandlePoints(WidgetTester tester) {
  final CustomPaint paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(EditorPointHandleLayer),
      matching: find.byWidgetPredicate(
        (Widget widget) =>
            widget is CustomPaint && widget.painter is EditorPointHandlePainter,
      ),
    ),
  );
  return (paint.painter! as EditorPointHandlePainter).points;
}

/// 타구별 궤적의 불투명도 (타구 순서)
List<double> _readFlightOpacities(WidgetTester tester) {
  final Finder trajectoryPaints = find.byWidgetPredicate(
    (Widget widget) =>
        widget is CustomPaint && widget.painter is TrajectoryPainter,
  );
  return tester
      .widgetList<AnimatedOpacity>(
        find.ancestor(
          of: trajectoryPaints,
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .map((AnimatedOpacity widget) => widget.opacity)
      .toList();
}

void main() {
  testWidgets('선 탭: 그 타구 선택, 나머지는 약 35%로 흐려지고 손잡이는 선택한 타구만', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    // 선택 없음: 손잡이 없음, 모두 그대로
    expect(readEditorState(tester).selectedFlightIndex, isNull);
    expect(_readHandlePoints(tester), isEmpty);
    expect(_readFlightOpacities(tester), <double>[1, 1]);

    await _tapFirstFlight(tester);
    expect(readEditorState(tester).selectedFlightIndex, 0);
    expect(_readFlightOpacities(tester), <double>[1, BsOpacity.dimmedFlight]);
    expect(BsOpacity.dimmedFlight, closeTo(0.35, 0.001));
    // 손잡이는 선택한 타구의 점만
    expect(_readHandlePoints(tester), readEditorState(tester).points);
    expect(_readHandlePoints(tester), hasLength(2));
    // 선을 눌러도 영상 위치는 그대로 (이동은 [이 타구로 이동]으로)
    expect(find.text('타구 1 · 0:01'), findsOneWidget);
  });

  testWidgets('선이 겹치면 더 가까운 선: 위 선 쪽을 누르면 타구 1, 아래 선 쪽이면 타구 2', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    final Offset firstLine = _findFirstFlightPosition(tester);

    await tester.tapAt(firstLine + const Offset(0, 4));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, 0);

    await tester.tapAt(firstLine + const Offset(0, 12));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, 1);
    expect(_readFlightOpacities(tester), <double>[BsOpacity.dimmedFlight, 1]);
    expect(_readHandlePoints(tester), readEditorState(tester).points);
  });

  testWidgets('빈 곳 탭: 선택 해제 (점은 추가하지 않음), 선택 없을 때는 아무 일 없음', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    await _tapFirstFlight(tester);
    final int pointCount = readEditorState(tester).points.length;

    final Offset emptySpace = findViewportPosition(
      tester,
      const Offset(0.5, 0.05),
    );
    await tester.tapAt(emptySpace);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, isNull);
    expect(readEditorState(tester).flights.first.points, hasLength(pointCount));
    expect(_readHandlePoints(tester), isEmpty);
    expect(_readFlightOpacities(tester), <double>[1, 1]);

    // 타구는 있는데 선택이 없으면 빈 곳 탭은 아무 일도 하지 않음
    await tester.tapAt(emptySpace);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, hasLength(2));
    expect(readEditorState(tester).selectedFlightIndex, isNull);
  });

  testWidgets('빈 곳 오래 누르기: 선택한 타구에 점 추가, 선택이 없으면 추가하지 않음', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await _pumpTwoFlights(tester);
    final Offset emptySpace = findViewportPosition(
      tester,
      const Offset(0.5, 0.05),
    );
    await tester.longPressAt(emptySpace);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights.first.points, hasLength(2));

    await _tapFirstFlight(tester);
    // 기존 점과 다른 시각에 추가
    playback.positionNotifier.value = const Duration(milliseconds: 1200);
    await tester.longPressAt(emptySpace);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, 0);
    expect(readEditorState(tester).points, hasLength(3));
    expect(readEditorState(tester).flights.last.points, hasLength(2));
  });

  testWidgets('타구가 없을 때 빈 곳 탭: 점을 찍어 새 궤적 시작', (WidgetTester tester) async {
    await pumpEditorLayout(tester);
    await tester.tapAt(findViewportPosition(tester, const Offset(0.4, 0.4)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, hasLength(1));
    expect(readEditorState(tester).selectedFlightIndex, 0);
  });

  testWidgets('선 오래 누르기: 타구 선택 + 햅틱, 같은 동작 줄', (WidgetTester tester) async {
    final List<String> hapticCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          hapticCalls.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _pumpTwoFlights(tester);

    await tester.longPressAt(_findFirstFlightPosition(tester));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, 0);
    expect(hapticCalls, isNotEmpty);
    expect(find.text('삭제'), findsOneWidget);
    expect(find.text('이 타구로 이동'), findsOneWidget);
    // 두 번 누르기로는 아무것도 하지 않음 (한 번 누르기와 같은 결과)
    await tester.tapAt(findViewportPosition(tester, const Offset(0.5, 0.05)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, isNull);
  });

  testWidgets('삭제: 확인 없이 지우고 알림 > 되돌리기로 복구, 약 4초 뒤 알림 사라짐', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    await _tapFirstFlight(tester);

    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, hasLength(1));
    expect(
      readEditorState(tester).flights.single.impactTime,
      const Duration(seconds: 3),
    );
    expect(find.text('타구 1을 삭제했어요'), findsOneWidget);
    expect(find.text('되돌리기'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, hasLength(2));
    expect(readEditorState(tester).selectedFlightIndex, 0);
    expect(find.text('타구 1을 삭제했어요'), findsNothing);

    // 다시 지우고 4초를 넘기면 알림이 사라짐 (타구는 그대로 지워진 채)
    await tester.tap(find.text('삭제'));
    await tester.pumpAndSettle();
    expect(find.text('타구 1을 삭제했어요'), findsOneWidget);
    await tester.pump(
      EditorNoticeNotifier.noticeDuration + const Duration(milliseconds: 100),
    );
    await tester.pumpAndSettle();
    expect(find.text('타구 1을 삭제했어요'), findsNothing);
    expect(readEditorState(tester).flights, hasLength(1));
  });

  testWidgets('점 손잡이 오래 누르기 삭제: 되돌리기 알림, 되돌리면 점 복구', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    await _tapFirstFlight(tester);
    // 선택한 타구의 첫 점 위치 (0.2, y)
    final Offset firstHandle = findViewportPosition(
      tester,
      const Offset(0.2, _firstFlightY),
    );
    await tester.longPressAt(firstHandle);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(1));
    expect(find.text('점 1을 삭제했어요'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights.first.points, hasLength(2));
  });

  testWidgets('확대 상태에서도 선 판정은 화면 거리 24 기준', (WidgetTester tester) async {
    await _pumpTwoFlights(tester);
    tester
        .widget<EditorVideoCanvas>(find.byType(EditorVideoCanvas))
        .canvasZoom
        .value = const CanvasZoom(
      scale: 2,
      translation: Offset(-60, -100),
    );
    await tester.pumpAndSettle();

    // 확대된 화면에서 첫 타구 선의 실제 위치
    final Rect layerRect = tester.getRect(find.byType(EditorPointHandleLayer));
    final Offset firstLine =
        layerRect.topLeft +
        Offset(layerRect.width * 0.5, layerRect.height * _firstFlightY);
    final Rect viewportRect = tester.getRect(
      find.byType(EditorCanvasGestureLayer),
    );
    expect(viewportRect.contains(firstLine), isTrue);

    // 화면 거리 30(반경 밖, 다른 타구 선과도 멀리)은 닿지 않음
    await tester.tapAt(firstLine + const Offset(0, -30));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, isNull);

    // 화면 거리 20(반경 안)은 그 타구 선택
    await tester.tapAt(firstLine + const Offset(0, -20));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, 0);
  });

  testWidgets('타구가 여럿이면 이름을 눌러 목록(번호·시각·자동/수동)에서 고름', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    await _tapFirstFlight(tester);

    await tester.tap(find.text('타구 1 · 0:01'));
    await tester.pumpAndSettle();
    expect(find.text('타구 고르기'), findsOneWidget);
    expect(find.text('타구 1 · 0:01 · 자동'), findsOneWidget);
    await tester.tap(find.text('타구 2 · 0:03 · 자동'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).selectedFlightIndex, 1);
    expect(find.text('타구 2 · 0:03'), findsOneWidget);
  });

  testWidgets('자동 결과로 복원: 자동 타구에서 점을 바꾼 뒤에만 눌림, 누르면 원래 점으로', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    await _tapFirstFlight(tester);
    final List<TrajectoryPoint> originalPoints = readEditorState(tester).points;
    expect(find.text('자동 결과로 복원'), findsOneWidget);
    // 바꾼 곳이 없으면 눌러도 변화 없음
    await tester.tap(find.text('자동 결과로 복원'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, originalPoints);

    readEditorContainer(tester).read(editorProvider.notifier).removePoint(0);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(1));
    await tester.tap(find.text('자동 결과로 복원'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, originalPoints);
  });

  testWidgets('선택한 타구가 없으면 안내 + 새 타구, 눌러 타구를 만들면 점 찍기', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    expect(find.text('선이나 눈금을 눌러 타구 고르기'), findsOneWidget);
    await tester.tap(find.text('새 타구'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, hasLength(3));
    expect(find.text('점 찍기'), findsOneWidget);
  });

  for (final Size screenSize in const <Size>[Size(375, 667), Size(320, 568)]) {
    testWidgets(
      '${screenSize.width.round()}x${screenSize.height.round()}: 동작 줄 넘침 없음 (타구 여럿 + 자동 결과로 복원)',
      (WidgetTester tester) async {
        await _pumpTwoFlights(tester, screenSize: screenSize);
        await _tapFirstFlight(tester);
        expect(find.text('자동 결과로 복원'), findsOneWidget);
        expect(find.text('이 타구로 이동'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('재생 중에는 선을 눌러도 선택하지 않음', (WidgetTester tester) async {
    final FakeEditorPlayback playback = await _pumpTwoFlights(tester);
    playback.isPlayingNotifier.value = true;
    await tester.pumpAndSettle();
    await _tapFirstFlight(tester);
    expect(readEditorState(tester).selectedFlightIndex, isNull);
  });
}
