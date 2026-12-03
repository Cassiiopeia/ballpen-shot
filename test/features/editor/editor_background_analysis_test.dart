import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auto_track/auto_track_test_factory.dart';
import '../library/shot_test_factory.dart';
import 'editor_layout_test_harness.dart';

/// 화면 밖 분석 진행을 시험이 직접 바꾸는 자리 (실제로는 분석 대기열이 채움)
final StateProvider<EditorAnalysisSnapshot> _snapshotProvider =
    StateProvider<EditorAnalysisSnapshot>(
      (Ref ref) => const EditorAnalysisSnapshot(),
    );

/// 정해 둔 편집 대상으로 시작
class _FixedSessionNotifier extends EditorSessionNotifier {
  _FixedSessionNotifier(this._session);

  final EditorSession _session;

  @override
  EditorSession build() => _session;
}

const String _shotId = 'linked';
const Duration _noticeDuration = Duration(seconds: 3);

void main() {
  late int cancelCallCount;
  late int restartCallCount;

  /// 화면 밖 분석에 연결된 저장된 샷으로 편집 화면을 띄움
  Future<void> pumpLinkedEditor(
    WidgetTester tester, {
    required Shot shot,
    EditorAnalysisSnapshot initialSnapshot = const EditorAnalysisSnapshot(),
    Size screenSize = const Size(375, 667),
  }) async {
    cancelCallCount = 0;
    restartCallCount = 0;
    await pumpEditorLayout(
      tester,
      screenSize: screenSize,
      overrides: [
        isAutoTrackSupportedProvider.overrideWithValue(true),
        shotRepositoryProvider.overrideWithValue(
          MemoryShotRepository(
            initialIndex: ShotLibraryIndex(shots: <Shot>[shot]),
          ),
        ),
        _snapshotProvider.overrideWith((Ref ref) => initialSnapshot),
        editorSessionProvider.overrideWith(
          () => _FixedSessionNotifier(
            EditorSession.savedShot(
              shot,
              savedVideoPath: 'video.mp4',
              analysisLink: EditorAnalysisLink(
                snapshot: _snapshotProvider,
                restartAnalysis: () => restartCallCount++,
                cancelAnalysis: () => cancelCallCount++,
              ),
            ),
          ),
        ),
      ],
    );
    await readEditorContainer(tester).read(shotLibraryProvider.future);
    await tester.pump();
  }

  void setSnapshot(WidgetTester tester, EditorAnalysisSnapshot snapshot) {
    readEditorContainer(tester).read(_snapshotProvider.notifier).state =
        snapshot;
  }

  Shot createEmptyShot() => createTestShot(
    id: _shotId,
    createdAt: DateTime(2026, 12, 2, 10),
    content: createTestShotContent(points: const <TrajectoryPoint>[]),
    analysis: ShotAnalysis.requested,
  );

  for (final Size screenSize in const <Size>[Size(375, 667), Size(390, 844)]) {
    testWidgets(
      '${screenSize.width.round()}x${screenSize.height.round()}: 화면 밖 분석의 단계·진행률을 따라 표시, 넘침 없음',
      (WidgetTester tester) async {
        await pumpLinkedEditor(
          tester,
          shot: createEmptyShot(),
          screenSize: screenSize,
          initialSnapshot: const EditorAnalysisSnapshot(
            phase: EditorAnalysisPhase.waiting,
            waitingAheadCount: 2,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('분석 대기 중 · 앞에 2개'), findsOneWidget);
        expect(find.text('0%'), findsNothing);

        setSnapshot(
          tester,
          const EditorAnalysisSnapshot(
            phase: EditorAnalysisPhase.analyzing,
            stage: AutoTrackStage.findingImpact,
            progress: 0.42,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('임팩트 찾는 중'), findsOneWidget);
        expect(find.text('42%'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('저장된 샷의 자동 분석 버튼은 화면 밖 다시 분석으로 전달', (WidgetTester tester) async {
    await pumpLinkedEditor(tester, shot: createEmptyShot());
    // 실제 편집 화면이 하는 분석 대상 지정
    readEditorContainer(
      tester,
    ).read(autoTrackProvider.notifier).prepare('video.mp4');
    readEditorContainer(
      tester,
    ).read(editorProvider.notifier).selectTab(EditorTab.video);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('자동 분석'));
    await tester.tap(find.text('자동 분석'));
    await tester.pump();
    expect(restartCallCount, 1);
  });

  testWidgets('편집기가 열려 있는 동안 끝나면 찍은 점이 없을 때 바로 적용', (
    WidgetTester tester,
  ) async {
    await pumpLinkedEditor(
      tester,
      shot: createEmptyShot(),
      initialSnapshot: const EditorAnalysisSnapshot(
        phase: EditorAnalysisPhase.analyzing,
      ),
    );
    setSnapshot(
      tester,
      EditorAnalysisSnapshot(
        phase: EditorAnalysisPhase.finished,
        autoTrackResult: createTestResult(confirmedTimes: const <double>[1, 4]),
      ),
    );
    await tester.pumpAndSettle();

    expect(readEditorState(tester).flights, hasLength(2));
    expect(find.text('타구 2개를 찾았어요'), findsOneWidget);
    await tester.pump(_noticeDuration);
  });

  testWidgets('이미 점을 찍었으면 덮어쓰지 않고 "자동 궤적 적용"으로 물음', (
    WidgetTester tester,
  ) async {
    await pumpLinkedEditor(
      tester,
      shot: createEmptyShot(),
      initialSnapshot: const EditorAnalysisSnapshot(
        phase: EditorAnalysisPhase.analyzing,
      ),
    );
    readEditorContainer(tester)
        .read(editorProvider.notifier)
        .addOrReplacePoint(Duration.zero, const Offset(0.5, 0.5));
    setSnapshot(
      tester,
      EditorAnalysisSnapshot(
        phase: EditorAnalysisPhase.finished,
        autoTrackResult: createTestResult(confirmedTimes: const <double>[1, 4]),
      ),
    );
    await tester.pumpAndSettle();

    expect(readEditorState(tester).flights, hasLength(1));
    expect(find.text('자동 궤적 적용'), findsOneWidget);

    await tester.tap(find.text('자동 궤적 적용'));
    await tester.pumpAndSettle();
    expect(readEditorState(tester).flights, hasLength(3));
    await tester.pump(_noticeDuration);
  });

  testWidgets('실패하면 알림, 분석 취소는 화면 밖 작업 취소로 전달', (WidgetTester tester) async {
    await pumpLinkedEditor(
      tester,
      shot: createEmptyShot(),
      initialSnapshot: const EditorAnalysisSnapshot(
        phase: EditorAnalysisPhase.analyzing,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('분석 취소'));
    await tester.pumpAndSettle();
    expect(cancelCallCount, 1);
    expect(find.byType(BsStatusPill), findsNothing);

    setSnapshot(
      tester,
      const EditorAnalysisSnapshot(phase: EditorAnalysisPhase.analyzing),
    );
    await tester.pump();
    setSnapshot(
      tester,
      const EditorAnalysisSnapshot(phase: EditorAnalysisPhase.failed),
    );
    await tester.pumpAndSettle();
    expect(find.text('영상을 분석하지 못했어요'), findsOneWidget);
    await tester.pump(_noticeDuration);
  });

  testWidgets('적용 대기 타구가 있는 샷을 열면 적용 여부를 묻고, 닫으면 버림', (
    WidgetTester tester,
  ) async {
    final Shot shot = createTestShot(
      id: _shotId,
      createdAt: DateTime(2026, 12, 2, 10),
      analysis: ShotAnalysis(
        status: ShotAnalysisStatus.finished,
        confirmedShotCount: 2,
        pendingFlights: <BallFlight>[
          for (final double time in const <double>[1, 4])
            BallFlight(
              points: createTestCandidate(time).points,
              impactTime: createTestCandidate(time).impactTime,
            ),
        ],
      ),
    );
    await pumpLinkedEditor(tester, shot: shot);
    await tester.pumpAndSettle();

    expect(find.text('자동 궤적 적용'), findsOneWidget);
    expect(readEditorState(tester).flights, hasLength(1));
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(BsStatusPill),
        matching: find.byIcon(Icons.close_rounded),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('자동 궤적 적용'), findsNothing);
    expect(
      readEditorContainer(tester)
          .read(shotLibraryProvider)
          .requireValue
          .findShot(_shotId)!
          .analysis!
          .pendingFlights,
      isEmpty,
    );
  });

  testWidgets('적용 대기 타구를 적용하면 사용자 궤적 옆에 추가됨', (WidgetTester tester) async {
    final Shot shot = createTestShot(
      id: _shotId,
      createdAt: DateTime(2026, 12, 2, 10),
      analysis: ShotAnalysis(
        status: ShotAnalysisStatus.finished,
        confirmedShotCount: 1,
        pendingFlights: <BallFlight>[
          BallFlight(
            points: createTestCandidate(4).points,
            impactTime: createTestCandidate(4).impactTime,
          ),
        ],
      ),
    );
    await pumpLinkedEditor(tester, shot: shot);
    await tester.pumpAndSettle();
    await tester.tap(find.text('자동 궤적 적용'));
    await tester.pumpAndSettle();

    expect(readEditorState(tester).flights, hasLength(2));
    expect(readEditorState(tester).hasUnsavedChanges, isTrue);
    await tester.pump(_noticeDuration);
  });
}
