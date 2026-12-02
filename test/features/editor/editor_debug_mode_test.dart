import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_debug_analysis_overlay.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

const List<TrajectoryPoint> _flightPoints = <TrajectoryPoint>[
  TrajectoryPoint(time: Duration.zero, position: Offset(0.2, 0.8)),
  TrajectoryPoint(time: Duration(seconds: 1), position: Offset(0.5, 0.4)),
  TrajectoryPoint(time: Duration(seconds: 2), position: Offset(0.8, 0.7)),
];

/// 편집 화면 + 메모리 설정 저장소, 궤적 점 3개를 제스처 없이 넣음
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

  testWidgets('기본: 분석 판단 패널 없음', (WidgetTester tester) async {
    await _pumpWithFlight(tester);
    expect(find.byType(EditorDebugAnalysisOverlay), findsNothing);
  });

  testWidgets('디버그 모드: 분석 판단 패널에 후보 판단값', (WidgetTester tester) async {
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
