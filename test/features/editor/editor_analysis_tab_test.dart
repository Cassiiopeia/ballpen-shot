import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/analysis_option_panel.dart';
import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import '../library/shot_test_factory.dart';
import 'editor_layout_test_harness.dart';

List<Override> _createOverrides() => <Override>[
  appPreferenceStoreProvider.overrideWithValue(MemoryAppPreferenceStore()),
  isAutoTrackSupportedProvider.overrideWithValue(true),
];

Shot _createShot(ShotAnalysis? analysis, {bool hasFlights = true}) =>
    createTestShot(
      id: 'shot-1',
      createdAt: DateTime(2026, 12, 5),
      analysis: analysis,
      content: hasFlights ? null : createTestShotContent(points: const []),
    );

/// 편집 화면을 띄우고 저장된 샷을 엶
Future<void> _openSavedShot(WidgetTester tester, Shot shot) async {
  await tester.pumpWidget(const SizedBox());
  await pumpEditorLayout(tester, overrides: _createOverrides());
  readEditorContainer(
    tester,
  ).read(editorSessionProvider.notifier).open(EditorSession.savedShot(shot));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('분석 탭: 지난 결과 변환, 여는 탭, 방식 카드 4개, 직접 설정 시트, 보관함 알림 (#215, #245)', (
    WidgetTester tester,
  ) async {
    await runRows(<String, Future<void> Function()>{
      '지난 분석 결과 변환: 기록 없음·대기·실패·타구·후보·못 찾음': () async {
        expect(
          LastAnalysisOutcome.fromShot(_createShot(null)),
          LastAnalysisOutcome.notAnalyzed,
        );
        expect(
          LastAnalysisOutcome.fromShot(_createShot(ShotAnalysis.requested)),
          isNull,
        );
        expect(
          LastAnalysisOutcome.fromShot(
            _createShot(const ShotAnalysis(status: ShotAnalysisStatus.failed)),
          ),
          LastAnalysisOutcome.failed,
        );
        expect(
          LastAnalysisOutcome.fromShot(
            _createShot(
              const ShotAnalysis(
                status: ShotAnalysisStatus.finished,
                confirmedShotCount: 2,
                possibleShotCount: 1,
              ),
            ),
          ),
          const LastAnalysisOutcome(
            LastAnalysisOutcomeKind.shotsFound,
            count: 2,
          ),
        );
        expect(
          LastAnalysisOutcome.fromCounts(
            confirmedShotCount: 0,
            possibleShotCount: 3,
          ),
          const LastAnalysisOutcome(
            LastAnalysisOutcomeKind.possiblesOnly,
            count: 3,
          ),
        );
        expect(
          LastAnalysisOutcome.fromCounts(
            confirmedShotCount: 0,
            possibleShotCount: 0,
          ),
          LastAnalysisOutcome.notFound,
        );
      },
      '보관함 알림: 문구·강조 칸 > 잠시 뒤 사라짐, 새 알림은 교체': () async {
        final ProviderContainer container = ProviderContainer();
        addTearDown(container.dispose);
        final LibraryNoticeNotifier notifier = container.read(
          libraryNoticeProvider.notifier,
        );
        notifier.showEditSavedWhileAnalyzing('shot-1');
        LibraryNotice? notice = container.read(libraryNoticeProvider);
        expect(notice?.message, '저장했어요');
        expect(notice?.highlightedShotId, 'shot-1');

        notifier.showAnalysisFinishedWithPending('shot-2');
        notice = container.read(libraryNoticeProvider);
        expect(notice?.message, '분석이 끝났어요');
        expect(notice?.highlightedShotId, 'shot-2');

        // 완료 저장 알림: 영상 저장 동작은 저장할 영상이 있을 때만, 동작이 있으면 더 오래 보임
        notifier.showShotSaved('shot-3', canSaveVideo: true);
        notice = container.read(libraryNoticeProvider);
        expect(notice?.message, '보관함에 저장했어요');
        expect(notice?.hasSaveVideoAction, isTrue);
        await tester.pump(LibraryNoticeNotifier.noticeDuration);
        expect(container.read(libraryNoticeProvider), isNotNull);
        notifier.showShotSaved('shot-4', canSaveVideo: false);
        expect(
          container.read(libraryNoticeProvider)?.hasSaveVideoAction,
          isFalse,
        );

        await tester.pump(LibraryNoticeNotifier.noticeDuration);
        expect(container.read(libraryNoticeProvider), isNull);
      },
      '어떤 샷이든 시트를 연 채 분석 탭으로 시작 (영상 크기 일정)': () async {
        await _openSavedShot(
          tester,
          _createShot(
            const ShotAnalysis(
              status: ShotAnalysisStatus.finished,
              confirmedShotCount: 1,
            ),
          ),
        );
        expect(readEditorState(tester).selectedTab, EditorTab.analysis);
        expect(readEditorState(tester).isOptionSheetOpen, isTrue);
        // 도크 첫 칸이 분석 탭
        expect(find.text('분석'), findsOneWidget);

        await _openSavedShot(
          tester,
          _createShot(const ShotAnalysis(status: ShotAnalysisStatus.failed)),
        );
        expect(readEditorState(tester).selectedTab, EditorTab.analysis);
        expect(find.text('분석하지 못했어요'), findsOneWidget);

        await _openSavedShot(tester, _createShot(null, hasFlights: false));
        expect(readEditorState(tester).selectedTab, EditorTab.analysis);
        expect(find.text('아직 자동 분석하지 않았어요'), findsOneWidget);
      },
      '방식 세그먼트 4칸(스크롤 없음), 직접 설정을 고르면 시트에 3항목, 자동 분석 버튼': () async {
        await _openSavedShot(tester, _createShot(null, hasFlights: false));
        readEditorContainer(
          tester,
        ).read(autoTrackProvider.notifier).prepare('video.mp4');
        await tester.pumpAndSettle();
        for (final String label in <String>['가장 빠르게', '빠르게', '가장 정확하게']) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
        expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
        expect(find.text(AnalysisMethodLabels.searchMethodTitle), findsNothing);
        expect(find.text(AnalysisOptionPanel.analyzeLabel), findsOneWidget);

        // 방식 4칸이 375x667에서도 스크롤 없이 패널 안에 다 보임
        final Rect panelRect = tester.getRect(find.byType(AnalysisOptionPanel));
        final List<Finder> visibleFinders = <Finder>[
          find.text('가장 빠르게'),
          find.byIcon(Icons.tune_rounded),
          find.text(AnalysisOptionPanel.analyzeLabel),
        ];
        for (final Finder finder in visibleFinders) {
          expect(
            panelRect.contains(tester.getRect(finder).bottomRight),
            isTrue,
            reason: finder.toString(),
          );
        }
        await tester.tap(find.byIcon(Icons.tune_rounded));
        await tester.pumpAndSettle();
        // 직접 설정은 지금 방식(기본 빠르게)에서 시작 > 시트에 3항목 모두 보임
        for (final String title in <String>[
          AnalysisMethodLabels.searchMethodTitle,
          AnalysisMethodLabels.searchRangeTitle,
          AnalysisMethodLabels.restBallCheckTitle,
        ]) {
          expect(find.text(title), findsOneWidget, reason: title);
        }
        expect(tester.takeException(), isNull);
      },
    });
  });
}
