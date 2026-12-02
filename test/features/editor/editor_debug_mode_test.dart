import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/point_handle_reveal_controller.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_debug_analysis_overlay.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

// 자동 숨김 시간보다 조금 더 기다림
final Duration _afterRevealDuration =
    PointHandleRevealController.defaultRevealDuration + Duration(seconds: 1);

const List<TrajectoryPoint> _flightPoints = <TrajectoryPoint>[
  TrajectoryPoint(time: Duration.zero, position: Offset(0.2, 0.8)),
  TrajectoryPoint(time: Duration(seconds: 1), position: Offset(0.5, 0.4)),
  TrajectoryPoint(time: Duration(seconds: 2), position: Offset(0.8, 0.7)),
];

double _readHandleOpacity(WidgetTester tester) {
  final Finder handles = find.byWidgetPredicate(
    (Widget widget) =>
        widget is CustomPaint && widget.painter is EditorPointHandlePainter,
  );
  return tester
      .widget<AnimatedOpacity>(
        find
            .ancestor(of: handles, matching: find.byType(AnimatedOpacity))
            .first,
      )
      .opacity;
}

/// 편집 화면 + 메모리 설정 저장소, 궤적 점 3개를 제스처 없이 넣음 (손잡이 숨김 상태로 시작)
Future<FakeEditorPlayback> _pumpWithFlight(WidgetTester tester) async {
  final FakeEditorPlayback playback = await pumpEditorLayout(
    tester,
    overrides: [
      appPreferenceStoreProvider.overrideWithValue(MemoryAppPreferenceStore()),
    ],
  );
  readEditorContainer(
    tester,
  ).read(editorProvider.notifier).replacePoints(_flightPoints);
  await tester.pumpAndSettle();
  return playback;
}

void main() {
  setUp(DiagnosticSummaryLog.clearForTest);

  testWidgets('기본: 궤적 점 손잡이 숨김, 분석 판단 패널 없음', (WidgetTester tester) async {
    await _pumpWithFlight(tester);
    expect(_readHandleOpacity(tester), 0);
    expect(find.byType(EditorDebugAnalysisOverlay), findsNothing);
  });

  testWidgets('숨은 곡선 탭: 점 추가 없이 손잡이 표시 > 잠시 뒤 자동 숨김', (
    WidgetTester tester,
  ) async {
    await _pumpWithFlight(tester);
    await tester.tapAt(findViewportPosition(tester, const Offset(0.5, 0.4)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(3));
    expect(_readHandleOpacity(tester), 1);

    await tester.pump(_afterRevealDuration);
    await tester.pumpAndSettle();
    expect(_readHandleOpacity(tester), 0);
  });

  testWidgets('숨은 점 길게 누르기: 삭제하지 않고 손잡이만 표시, 표시 중 길게 누르면 삭제', (
    WidgetTester tester,
  ) async {
    await _pumpWithFlight(tester);
    final Offset pointPosition = findViewportPosition(
      tester,
      const Offset(0.5, 0.4),
    );
    await tester.longPressAt(pointPosition);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(3));
    expect(_readHandleOpacity(tester), 1);

    await tester.longPressAt(pointPosition);
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(2));
  });

  testWidgets('빈 곳 탭: 점 추가 + 손잡이 표시', (WidgetTester tester) async {
    final FakeEditorPlayback playback = await _pumpWithFlight(tester);
    // 기존 점이 없는 시각에 찍어야 새 점 (같은 시각이면 위치 교체)
    playback.positionNotifier.value = const Duration(seconds: 3);
    await tester.tapAt(findViewportPosition(tester, const Offset(0.1, 0.1)));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(4));
    expect(_readHandleOpacity(tester), 1);
  });

  testWidgets('디버그 모드: 손잡이 상시 표시 + 분석 판단 패널에 후보 판단값', (
    WidgetTester tester,
  ) async {
    await _pumpWithFlight(tester);
    final ProviderContainer container = readEditorContainer(tester);
    DiagnosticSummaryLog.record(const <String>[
      'analysis swing.mp4',
      'sound : transients=4',
      'candidate : t=3.50s kind=ballLaunch confidence=0.80 click=0.20'
          ' hasAudio=true sanity=ok > demoted to possible (click below minimum)',
      'result : success confirmed=0 possible=1',
    ]);
    container
        .read(editorSessionProvider.notifier)
        .open(EditorSession.newVideo(sourceVideoPath: '/videos/swing.mp4'));
    container.read(editorProvider.notifier).replacePoints(_flightPoints);
    await container
        .read(debugModeProvider.notifier)
        .setEnabled(isEnabled: true);
    await tester.pumpAndSettle();

    expect(_readHandleOpacity(tester), 1);
    await tester.pump(_afterRevealDuration);
    await tester.pumpAndSettle();
    expect(_readHandleOpacity(tester), 1);

    expect(find.text(EditorDebugAnalysisOverlay.title), findsOneWidget);
    expect(
      find.text('3.50s · ballLaunch · 신뢰도 0.80 · 타구음 0.20'),
      findsOneWidget,
    );
    expect(
      find.text('건전성 ok > demoted to possible (click below minimum)'),
      findsOneWidget,
    );
    expect(find.text('sound : transients=4'), findsOneWidget);
  });

  testWidgets('디버그 모드: 이 영상의 분석 기록이 없으면 없음 문구', (WidgetTester tester) async {
    await _pumpWithFlight(tester);
    await readEditorContainer(
      tester,
    ).read(debugModeProvider.notifier).setEnabled(isEnabled: true);
    await tester.pumpAndSettle();
    expect(find.text(EditorDebugAnalysisOverlay.noRecordLabel), findsOneWidget);
  });
}
