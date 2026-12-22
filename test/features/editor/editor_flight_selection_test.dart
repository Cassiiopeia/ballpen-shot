import 'dart:async';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_canvas_gesture_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_painter.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_single_point_hint.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_transport_controls.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_visibility_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_loupe.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_opacity.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';
import '../../support/table_test_runner.dart';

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

/// 끌기 확대경이 트리에 있는지: 확대경만 영상(blueGrey)을 한 번 더 그림
bool _isLoupeShown(WidgetTester tester) => find
    .descendant(of: find.byType(BsLoupe), matching: find.byType(ColoredBox))
    .evaluate()
    .isNotEmpty;

// 화면에 그리는 점 1개 안내 문구 (단어 단위 줄바꿈 이음표 포함)
final String _singlePointHintText = KoreanLineBreak.keepWordsWhole(
  EditorSinglePointHint.message,
);

/// 점 1개 안내 투명도 (안내가 없으면 null)
double? _readSinglePointHintOpacity(WidgetTester tester) {
  final Finder hintText = find.text(_singlePointHintText);
  if (hintText.evaluate().isEmpty) return null;
  return tester
      .widget<AnimatedOpacity>(
        find.ancestor(of: hintText, matching: find.byType(AnimatedOpacity)),
      )
      .opacity;
}

void main() {
  testWidgets('선 탭 선택 표: 선택, 가까운 선, 빈 곳 해제, 삭제·되돌리기, 확대 상태, 점 1개 안내, 끌기 확대경', (
    WidgetTester tester,
  ) async {
    await runRows(<String, FutureOr<void> Function()>{
      '선 탭: 그 타구 선택, 나머지는 약 35%로 흐려지고 손잡이는 선택한 타구만': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        await _pumpTwoFlights(tester);
        // 선택 없음: 손잡이 없음, 모두 그대로
        expect(readEditorState(tester).selectedFlightIndex, isNull);
        expect(_readHandlePoints(tester), isEmpty);
        expect(_readFlightOpacities(tester), <double>[1, 1]);

        await _tapFirstFlight(tester);
        expect(readEditorState(tester).selectedFlightIndex, 0);
        expect(_readFlightOpacities(tester), <double>[
          1,
          BsOpacity.dimmedFlight,
        ]);
        expect(BsOpacity.dimmedFlight, closeTo(0.35, 0.001));
        // 손잡이는 선택한 타구의 점만
        expect(_readHandlePoints(tester), readEditorState(tester).points);
        expect(_readHandlePoints(tester), hasLength(2));
        // 타구 줄에 선택한 타구 표시 (영상 위치 이동은 [이 타구로 이동] 아이콘으로)
        expect(find.text('타구 1/2'), findsOneWidget);
      },
      '선이 겹치면 더 가까운 선: 위 선 쪽을 누르면 타구 1, 아래 선 쪽이면 타구 2': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        await _pumpTwoFlights(tester);
        final Offset firstLine = _findFirstFlightPosition(tester);

        await tester.tapAt(firstLine + const Offset(0, 4));
        await tester.pumpAndSettle();
        expect(readEditorState(tester).selectedFlightIndex, 0);

        await tester.tapAt(firstLine + const Offset(0, 12));
        await tester.pumpAndSettle();
        expect(readEditorState(tester).selectedFlightIndex, 1);
        expect(_readFlightOpacities(tester), <double>[
          BsOpacity.dimmedFlight,
          1,
        ]);
        expect(_readHandlePoints(tester), readEditorState(tester).points);
      },
      '빈 곳 탭: 열린 옵션 시트는 먼저 닫고, 다음 탭에 선택 해제 (점은 추가하지 않음), 선택 없을 때는 아무 일 없음':
          () async {
            // 이전 행의 화면·상태를 버림
            await tester.pumpWidget(const SizedBox());
            await _pumpTwoFlights(tester);
            await _tapFirstFlight(tester);
            final int pointCount = readEditorState(tester).points.length;

            // 영상 위 타구 줄(위 48) 아래, 자르기 버튼 줄 아래 빈 곳
            final Offset emptySpace = findViewportPosition(
              tester,
              const Offset(0.5, 0.37),
            );
            await tester.tapAt(emptySpace);
            await tester.pumpAndSettle();
            expect(readEditorState(tester).isOptionSheetOpen, isFalse);
            expect(readEditorState(tester).selectedFlightIndex, 0);
            // 두 번 탭(확대)으로 세지 않게 떨어진 빈 곳
            await tester.tapAt(
              findViewportPosition(tester, const Offset(0.5, 0.42)),
            );
            await tester.pumpAndSettle();
            expect(readEditorState(tester).selectedFlightIndex, isNull);
            expect(
              readEditorState(tester).flights.first.points,
              hasLength(pointCount),
            );
            expect(_readHandlePoints(tester), isEmpty);
            expect(_readFlightOpacities(tester), <double>[1, 1]);

            // 타구는 있는데 선택이 없으면 빈 곳 탭은 아무 일도 하지 않음
            await tester.tapAt(emptySpace);
            await tester.pumpAndSettle();
            expect(readEditorState(tester).flights, hasLength(2));
            expect(readEditorState(tester).selectedFlightIndex, isNull);
          },
      '삭제: 확인 없이 지우고 알림 > 되돌리기로 복구, 약 4초 뒤 알림 사라짐': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        await _pumpTwoFlights(tester);
        await _tapFirstFlight(tester);

        await tester.tap(find.byIcon(Icons.delete_outline_rounded));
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
        await tester.tap(find.byIcon(Icons.delete_outline_rounded));
        await tester.pumpAndSettle();
        expect(find.text('타구 1을 삭제했어요'), findsOneWidget);
        await tester.pump(
          EditorNoticeNotifier.noticeDuration +
              const Duration(milliseconds: 100),
        );
        await tester.pumpAndSettle();
        expect(find.text('타구 1을 삭제했어요'), findsNothing);
        expect(readEditorState(tester).flights, hasLength(1));
      },
      '점 끌기 확대경 (#316, #362): 끄는 동안만 보임, 놓기·취소·앱 비활성이면 사라짐': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        await _pumpTwoFlights(tester);
        await _tapFirstFlight(tester);
        expect(_isLoupeShown(tester), isFalse);

        Future<TestGesture> startPointDrag() async {
          final Offset firstPoint = readEditorState(
            tester,
          ).flights.first.points.first.position;
          final TestGesture gesture = await tester.startGesture(
            findViewportPosition(tester, firstPoint),
          );
          await gesture.moveBy(const Offset(30, -20));
          await tester.pumpAndSettle();
          expect(_isLoupeShown(tester), isTrue);
          return gesture;
        }

        final TestGesture released = await startPointDrag();
        expect(
          readEditorState(tester).flights.first.points.first.position.dy,
          lessThan(_firstFlightY),
        );
        await released.up();
        await tester.pumpAndSettle();
        expect(_isLoupeShown(tester), isFalse);

        final TestGesture cancelled = await startPointDrag();
        await cancelled.cancel();
        await tester.pumpAndSettle();
        expect(_isLoupeShown(tester), isFalse);

        final TestGesture interrupted = await startPointDrag();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pumpAndSettle();
        expect(_isLoupeShown(tester), isFalse);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await interrupted.up();
        await tester.pumpAndSettle();
      },
      '점 길게 누르기 (#362): 지우지 않고 선택 + 확대경, 이어서 끌기, 옮기지 않으면 되돌리기 기록 없음': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        await _pumpTwoFlights(tester);
        await _tapFirstFlight(tester);
        final List<TrajectoryPoint> before = readEditorState(tester).points;
        final Offset firstPoint = findViewportPosition(
          tester,
          before.first.position,
        );
        Future<TestGesture> holdFirstPoint() async {
          final TestGesture gesture = await tester.startGesture(firstPoint);
          await tester.pump(
            kLongPressTimeout + const Duration(milliseconds: 100),
          );
          await tester.pumpAndSettle();
          expect(readEditorState(tester).selectedPointIndex, 0);
          expect(_isLoupeShown(tester), isTrue);
          return gesture;
        }

        final TestGesture stillHold = await holdFirstPoint();
        await stillHold.up();
        await tester.pumpAndSettle();
        expect(readEditorState(tester).points, before);
        expect(_isLoupeShown(tester), isFalse);

        // 바로 끌기 판정 거리보다 짧게 옮겨도 따라옴
        final TestGesture holdAndDrag = await holdFirstPoint();
        await holdAndDrag.moveBy(const Offset(0, -12));
        await tester.pump();
        await holdAndDrag.up();
        await tester.pumpAndSettle();
        expect(readEditorState(tester).points, hasLength(before.length));
        expect(
          readEditorState(tester).points.first.position.dy,
          lessThan(before.first.position.dy),
        );
        expect(_isLoupeShown(tester), isFalse);

        readEditorContainer(tester).read(editorProvider.notifier).undo();
        await tester.pumpAndSettle();
        expect(readEditorState(tester).flights.first.points, before);
      },
      '되돌리기 (#390): 점 선택 유지, 다시 실행 버튼이 생겨도 되돌리기 버튼 자리 그대로': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        await _pumpTwoFlights(tester);
        await _tapFirstFlight(tester);
        final EditorNotifier editorNotifier = readEditorContainer(
          tester,
        ).read(editorProvider.notifier);
        editorNotifier.selectPoint(0);
        editorNotifier.beginPointDrag(0);
        editorNotifier.movePoint(0, const Offset(0.3, 0.4));
        await tester.pumpAndSettle();
        final Finder undoButton = find.byIcon(Icons.undo_rounded);
        final Offset undoCenterBefore = tester.getCenter(undoButton);

        await tester.tap(undoButton);
        await tester.pumpAndSettle();
        expect(readEditorState(tester).canRedo, isTrue);
        expect(readEditorState(tester).selectedPointIndex, 0);
        expect(tester.getCenter(undoButton), undoCenterBefore);
      },
      '편집 중 선택한 타구 선 (#389): 멈춘 동안 스타일 선을 끝까지, 재생 중이거나 선택 안 한 타구는 시간에 맞춰':
          () async {
            // 이전 행의 화면·상태를 버림
            await tester.pumpWidget(const SizedBox());
            final FakeEditorPlayback playback = await _pumpTwoFlights(tester);
            List<bool> readFullPathFlags() => tester
                .widgetList<CustomPaint>(
                  find.byWidgetPredicate(
                    (Widget widget) =>
                        widget is CustomPaint &&
                        widget.painter is TrajectoryPainter,
                  ),
                )
                .map(
                  (CustomPaint paint) =>
                      (paint.painter! as TrajectoryPainter).isFullPathVisible,
                )
                .toList();
            expect(readFullPathFlags(), <bool>[false, false]);

            await _tapFirstFlight(tester);
            expect(readFullPathFlags(), <bool>[true, false]);

            await playback.togglePlayback();
            await tester.pumpAndSettle();
            expect(readFullPathFlags(), <bool>[false, false]);
          },
      '구간 반복 탭(프리셋)에서 점 끌기·되돌리기는 재생을 시작하지 않음 (#388)': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        final FakeEditorPlayback playback = await _pumpTwoFlights(tester);
        await _tapFirstFlight(tester);
        final EditorNotifier editorNotifier = readEditorContainer(
          tester,
        ).read(editorProvider.notifier);
        // 프리셋 탭을 열면 구간 반복이 시작됨 > 사용자가 멈춤
        editorNotifier.selectTab(EditorTab.preset);
        await tester.pumpAndSettle();
        expect(playback.isPlaying.value, isTrue);
        await playback.togglePlayback();
        await tester.pumpAndSettle();

        final TestGesture drag = await tester.startGesture(
          findViewportPosition(
            tester,
            readEditorState(tester).flights.first.points.last.position,
          ),
        );
        await drag.moveBy(const Offset(0, -30));
        await tester.pump();
        await drag.moveBy(const Offset(0, -10));
        await tester.pump();
        expect(playback.isPlaying.value, isFalse);
        await drag.up();
        await tester.pumpAndSettle();
        expect(playback.isPlaying.value, isFalse);

        editorNotifier.undo();
        await tester.pumpAndSettle();
        expect(playback.isPlaying.value, isFalse);
      },
      '확대 상태에서도 선 판정은 화면 거리 24 기준': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        await _pumpTwoFlights(tester);
        // 빈 곳 탭이 시트를 닫아 영상 크기가 바뀌지 않게 먼저 닫음
        readEditorContainer(
          tester,
        ).read(editorProvider.notifier).closeOptionSheet();
        await tester.pumpAndSettle();
        final Size viewportSize = tester.getSize(
          find.byType(EditorCanvasGestureLayer),
        );
        tester
            .widget<EditorVideoCanvas>(find.byType(EditorVideoCanvas))
            .canvasZoom
            .value = CanvasZoom(
          scale: 2,
          // 첫 타구 선(y 0.5)이 뷰포트 가운데에 오게
          translation: Offset(
            -viewportSize.width / 2,
            viewportSize.height * (0.5 - 2 * _firstFlightY),
          ),
        );
        await tester.pumpAndSettle();

        // 확대된 화면에서 첫 타구 선의 실제 위치
        final Rect layerRect = tester.getRect(
          find.byType(EditorPointHandleLayer),
        );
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
      },
      '확대해 꼭짓점이 타구 줄 밑으로 들어가도 그 점 탭이 점을 선택(#417)': () async {
        await tester.pumpWidget(const SizedBox());
        await pumpEditorLayout(
          tester,
          overrides: [
            appPreferenceStoreProvider.overrideWithValue(
              MemoryAppPreferenceStore(),
            ),
          ],
        );
        readEditorContainer(tester).read(editorProvider.notifier)
          ..closeOptionSheet()
          ..addFlights(<BallFlight>[
            BallFlight(
              impactTime: Duration.zero,
              points: const <TrajectoryPoint>[
                TrajectoryPoint(
                  time: Duration.zero,
                  position: Offset(0.5, 0.1),
                ),
                TrajectoryPoint(
                  time: Duration(seconds: 1),
                  position: Offset(0.8, 0.5),
                ),
              ],
            ),
          ]);
        await tester.pumpAndSettle();
        final Size viewportSize = tester.getSize(
          find.byType(EditorCanvasGestureLayer),
        );
        // 2배 > 꼭짓점(0.5, 0.1)이 뷰포트 위쪽 가운데 (영상 위 줄 자리)
        const double apexFromTop = 24;
        tester
            .widget<EditorVideoCanvas>(find.byType(EditorVideoCanvas))
            .canvasZoom
            .value = CanvasZoom(
          scale: 2,
          translation: Offset(
            -viewportSize.width / 2,
            apexFromTop - 2 * 0.1 * viewportSize.height,
          ),
        );
        await tester.pumpAndSettle();
        final Rect viewportRect = tester.getRect(
          find.byType(EditorCanvasGestureLayer),
        );
        await tester.tapAt(
          viewportRect.topLeft + Offset(viewportSize.width / 2, apexFromTop),
        );
        await tester.pumpAndSettle();
        expect(readEditorState(tester).selectedPointIndex, 0);
      },
      '점 1개 안내: 점이 1개가 되면 점 위에 3초, 2개가 되면 바로 사라짐': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        final FakeEditorPlayback playback = await pumpEditorLayout(
          tester,
          isOptionSheetOpen: false,
          overrides: [
            appPreferenceStoreProvider.overrideWithValue(
              MemoryAppPreferenceStore(),
            ),
          ],
        );
        final Offset firstPoint = findViewportPosition(
          tester,
          const Offset(0.4, 0.4),
        );
        await tester.tapAt(firstPoint);
        await tester.pumpAndSettle();
        expect(readEditorState(tester).points, hasLength(1));
        expect(_readSinglePointHintOpacity(tester), 1);
        // 점보다 위에 표시
        expect(
          tester.getRect(find.text(_singlePointHintText)).bottom,
          lessThan(firstPoint.dy),
        );
        // 2개가 되면 선이 생기므로 안내 없음
        final EditorNotifier editorNotifier = readEditorContainer(
          tester,
        ).read(editorProvider.notifier);
        editorNotifier.addOrReplacePoint(
          playback.position.value + const Duration(milliseconds: 500),
          const Offset(0.7, 0.6),
        );
        await tester.pumpAndSettle();
        expect(readEditorState(tester).points, hasLength(2));
        expect(_readSinglePointHintOpacity(tester), isNull);

        // 다시 1개가 되면 다시 표시, 3초 뒤 사라짐
        editorNotifier.removePoint(1);
        await tester.pumpAndSettle();
        expect(_readSinglePointHintOpacity(tester), 1);
        await tester.pump(
          EditorSinglePointHint.visibleDuration +
              const Duration(milliseconds: 100),
        );
        await tester.pumpAndSettle();
        expect(_readSinglePointHintOpacity(tester), 0);
      },
      '선 숨기기 (#245): 선 숨김, 탭으로 고르지 않음, 프레임 이동은 그대로, 다시 누르면 보임': () async {
        // 이전 행의 화면·상태를 버림
        await tester.pumpWidget(const SizedBox());
        final FakeEditorPlayback playback = await _pumpTwoFlights(tester);
        final Finder trajectoryLayers = find.ancestor(
          of: find.byType(EditorPointHandleLayer),
          matching: find.byType(Visibility),
        );
        await tester.tap(
          find.bySemanticsLabel(
            EditorTrajectoryVisibilityButton.hideTrajectoryLabel,
          ),
        );
        await tester.pumpAndSettle();
        expect(readEditorState(tester).isTrajectoryVisible, isFalse);
        expect(tester.widget<Visibility>(trajectoryLayers).visible, isFalse);

        // 숨긴 선 자리를 눌러도 타구를 고르지 않음 (시트를 닫아 선 자리가 겹침 밖에 오게)
        readEditorContainer(
          tester,
        ).read(editorProvider.notifier).closeOptionSheet();
        await tester.pumpAndSettle();
        await _tapFirstFlight(tester);
        expect(readEditorState(tester).selectedFlightIndex, isNull);

        // 숨긴 채로 +1 프레임 이동
        await tester.tap(
          find.bySemanticsLabel(EditorTransportControls.nextFrameLabel),
        );
        await tester.pumpAndSettle();
        expect(playback.position.value, playback.frameStep);

        await tester.tap(
          find.bySemanticsLabel(
            EditorTrajectoryVisibilityButton.showTrajectoryLabel,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<Visibility>(trajectoryLayers).visible, isTrue);
      },
      '영상 위 동작(#333): 좌우 밀기 = 프레임 넘기기(재생 멈춤), 빈 곳 두 번 탭 = 2배 <-> 원래 크기, 프레임 버튼 길게 = 연속, 속도 버튼 순환':
          () async {
            // 이전 행의 화면·상태를 버림
            await tester.pumpWidget(const SizedBox());
            final FakeEditorPlayback playback = await _pumpTwoFlights(tester);
            readEditorContainer(
              tester,
            ).read(editorProvider.notifier).closeOptionSheet();
            await tester.pumpAndSettle();
            final Offset emptySpace = findViewportPosition(
              tester,
              const Offset(0.5, 0.37),
            );

            playback.isPlayingNotifier.value = true;
            await tester.dragFrom(emptySpace, const Offset(100, 0));
            await tester.pumpAndSettle();
            expect(playback.isPlaying.value, isFalse);
            final int swipedFrame = playback.toFrameIndex(
              playback.position.value,
            );
            expect(swipedFrame, inInclusiveRange(5, 10));

            Future<void> tapTwice() async {
              await tester.tapAt(emptySpace);
              await tester.pump(const Duration(milliseconds: 50));
              await tester.tapAt(emptySpace);
              await tester.pumpAndSettle();
            }

            CanvasZoom readZoom() => tester
                .widget<EditorVideoCanvas>(find.byType(EditorVideoCanvas))
                .canvasZoom
                .value;
            await tapTwice();
            expect(readZoom().scale, CanvasZoom.doubleTapScale);
            await tapTwice();
            expect(readZoom(), CanvasZoom.identity);

            final TestGesture hold = await tester.startGesture(
              tester.getCenter(
                find.bySemanticsLabel(EditorTransportControls.nextFrameLabel),
              ),
            );
            await tester.pump(const Duration(milliseconds: 900));
            await hold.up();
            await tester.pumpAndSettle();
            expect(
              playback.toFrameIndex(playback.position.value),
              greaterThanOrEqualTo(swipedFrame + 3),
            );

            await tester.tap(find.text('1x'));
            await tester.pumpAndSettle();
            expect(readEditorState(tester).playbackSpeed, 0.5);
            expect(find.text('타구 2개'), findsOneWidget);
          },
    });
  });

  testWidgets('착지 점이 아래 안내 줄 밑에 있어도 다시 끌 수 있음 (#648)', (
    WidgetTester tester,
  ) async {
    await _pumpTwoFlights(tester);
    await _tapFirstFlight(tester);
    Future<void> dragLanding(Offset target) async {
      final Offset from = findViewportPosition(
        tester,
        readEditorState(tester).points.last.position,
      );
      final TestGesture gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(findViewportPosition(tester, target));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await dragLanding(const Offset(0.5, 0.9));
    await dragLanding(const Offset(0.3, 0.4));
    expect(readEditorState(tester).points.last.position.dy, lessThan(0.6));
  });
}
