import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_list_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_visibility_button.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../editor/editor_layout_test_harness.dart';
import '../editor/export/video_export_test_support.dart';
import '../home/home_page_test_harness.dart';
import '../library/shot_test_factory.dart';

// 가장 좁은 화면(375x667) x 큰 글자(1.3배)에서 주요 화면의 넘침(overflow)·예외·48 미만(편집 화면 폭은 44 미만) 터치 대상이 없는지
const Size _screenSize = Size(375, 667);
// 좁은 Android 화면 (편집 위 줄 넘침 확인)
const Size _narrowScreenSize = Size(360, 800);
// 큰 화면 (iPhone Pro Max급)
const Size _largeScreenSize = Size(440, 956);
// 편집 화면 터치 대상: 좁은 폭의 색 견본·그라데이션 칸은 폭 44 까지 (높이는 48)
const MinimumTapTargetGuideline _editorTapTargetGuideline =
    MinimumTapTargetGuideline(
      size: Size(44, 48),
      link: 'https://support.google.com/accessibility/android/answer/7101858',
    );
// 시스템 글자 크기를 크게 키운 경우
const double _largeTextScaleFactor = 1.3;

/// 넘침·레이아웃 예외가 없는지 (Flutter는 overflow를 예외로 던짐)
void _expectNoLayoutException(WidgetTester tester, String reason) {
  expect(tester.takeException(), isNull, reason: reason);
}

// 옵션 시트에서 스크롤 없이 다 보여야 하는 탭 (프리셋·효과는 큰 글자에서 시트 최대 높이를 넘어 스크롤)
const Set<EditorTab> _tabsShownWithoutScroll = <EditorTab>{EditorTab.color};

/// 옵션 시트 안 세로 스크롤이 내용을 가리지 않는지 (스크롤 영역은 잘라도 넘침 예외가 없음, #300)
void _expectOptionSheetNotClipped(WidgetTester tester, EditorTab tab) {
  final Finder verticalScrollables = find.descendant(
    of: find.byKey(const ValueKey<String>('optionSheet')),
    matching: find.byWidgetPredicate(
      (Widget widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    ),
  );
  for (final ScrollableState scrollable in tester.stateList<ScrollableState>(
    verticalScrollables,
  )) {
    expect(
      scrollable.position.maxScrollExtent,
      0,
      reason: '옵션 시트 ${tab.name} 탭 내용이 잘림',
    );
  }
}

BallFlight _createFlight(int impactSeconds, {bool isAuto = true}) => BallFlight(
  impactTime: isAuto ? Duration(seconds: impactSeconds) : null,
  points: <TrajectoryPoint>[
    TrajectoryPoint(
      time: Duration(seconds: impactSeconds),
      position: const Offset(0.2, 0.7),
    ),
    TrajectoryPoint(
      time: Duration(seconds: impactSeconds, milliseconds: 600),
      position: const Offset(0.5, 0.3),
    ),
    TrajectoryPoint(
      time: Duration(seconds: impactSeconds, milliseconds: 1400),
      position: const Offset(0.8, 0.6),
    ),
  ],
);

/// 분석 상태별 샷 (일반, 못 찾음, 후보만, 실패, 적용 대기)
List<Shot> _createShotsInEveryAnalysisState() {
  final DateTime day = DateTime(2026, 12, 2, 9);
  return <Shot>[
    createTestShot(id: 'plain', createdAt: day, isFavorite: true),
    createTestShot(
      id: 'not_found',
      createdAt: day.add(const Duration(minutes: 1)),
      analysis: ShotAnalysis(
        status: ShotAnalysisStatus.finished,
        attemptCount: 1,
        completedAt: day,
      ),
    ),
    createTestShot(
      id: 'possibles',
      createdAt: day.add(const Duration(minutes: 2)),
      analysis: ShotAnalysis(
        status: ShotAnalysisStatus.finished,
        attemptCount: 1,
        possibleShotCount: 12,
        completedAt: day,
      ),
    ),
    createTestShot(
      id: 'failed',
      createdAt: day.add(const Duration(minutes: 3)),
      analysis: ShotAnalysis(
        status: ShotAnalysisStatus.failed,
        attemptCount: 2,
        completedAt: day,
      ),
    ),
    createTestShot(
      id: 'pending_flights',
      createdAt: day.add(const Duration(minutes: 4)),
      analysis: ShotAnalysis(
        status: ShotAnalysisStatus.finished,
        attemptCount: 1,
        confirmedShotCount: 1,
        completedAt: day,
        pendingFlights: <BallFlight>[_createFlight(1)],
      ),
    ),
  ];
}

/// 큰 글자 배율·애니메이션 끔으로 위젯 하나를 화면 크기에 맞춰 띄움
Future<void> _pumpWidgetOnScreen(
  WidgetTester tester,
  Size screenSize,
  Widget home, {
  List<Override> overrides = const <Override>[],
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: buildBsTheme(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: const TextScaler.linear(_largeTextScaleFactor),
          ),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('시작 화면과 보관함(분석 상태 딱지, 선택 모드)', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    {
      await pumpHomePage(
        tester,
        screenSize: _screenSize,
        textScaleFactor: _largeTextScaleFactor,
      );
      expect(find.text('영상 고르기'), findsOneWidget);
      _expectNoLayoutException(tester, '시작 화면');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    }
    // 이전 화면과 상태를 버림
    await tester.pumpWidget(const SizedBox());
    {
      await pumpHomePage(
        tester,
        screenSize: _screenSize,
        savedShots: _createShotsInEveryAnalysisState(),
        textScaleFactor: _largeTextScaleFactor,
      );
      for (final String badgeLabel in <String>[
        '못 찾음',
        '실패',
        '적용 대기',
        '후보 12개',
      ]) {
        expect(find.text(badgeLabel), findsOneWidget, reason: badgeLabel);
      }
      _expectNoLayoutException(tester, '보관함');

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

      await tester.tap(find.text('선택'));
      await tester.pumpAndSettle();
      _expectNoLayoutException(tester, '보관함 선택 모드');
      await tester.tap(find.byKey(const ValueKey<String>('plain')));
      await tester.pumpAndSettle();
      _expectNoLayoutException(tester, '보관함 1개 선택');
    }

    semantics.dispose();
  });

  testWidgets('설정과 의견 보내기(긴 입력)', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    {
      await pumpHomePage(
        tester,
        screenSize: _screenSize,
        textScaleFactor: _largeTextScaleFactor,
      );
      await tester.tap(find.bySemanticsLabel('설정'));
      await tester.pumpAndSettle();
      expect(find.text('앱 버전'), findsOneWidget);
      _expectNoLayoutException(tester, '설정');

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

      await tester.ensureVisible(find.text('의견 보내기'));
      await tester.pumpAndSettle();
      _expectNoLayoutException(tester, '설정 아래쪽');
      await tester.tap(find.text('의견 보내기'));
      await tester.pumpAndSettle();
      expect(find.text('메일 보내기'), findsOneWidget);
      _expectNoLayoutException(tester, '의견 보내기');

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

      await tester.enterText(find.byType(TextField), '긴 의견 ' * 40);
      await tester.pumpAndSettle();
      _expectNoLayoutException(tester, '의견 보내기 긴 입력');
    }

    semantics.dispose();
  });

  testWidgets('타구 고르기 시트와 영상 저장 시트(설정, 실패)', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    {
      await _pumpWidgetOnScreen(
        tester,
        _screenSize,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => EditorFlightListSheet.show(
              context: context,
              flights: <BallFlight>[
                for (int index = 0; index < 8; index++)
                  _createFlight(index * 3 + 1, isAuto: index.isEven),
              ],
              selectedFlightIndex: 1,
            ),
            child: const Text('열기'),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
      expect(find.text(EditorFlightListSheet.title), findsOneWidget);
      _expectNoLayoutException(tester, '타구 고르기 시트');
    }
    // 이전 화면과 상태를 버림
    await tester.pumpWidget(const SizedBox());
    {
      final Directory workDirectory = Directory.systemTemp.createTempSync(
        'ui_audit_export',
      );
      addTearDown(() => workDirectory.deleteSync(recursive: true));
      final FakeVideoExportEngine engine = FakeVideoExportEngine();
      final FakeExportedVideoDelivery delivery = FakeExportedVideoDelivery();
      await _pumpWidgetOnScreen(
        tester,
        _screenSize,
        Scaffold(
          body: EditorExportSheet(
            sourceVideoBytes: 100 * 1024 * 1024,
            sourceShortSidePixels: 2160,
            onSavePressed: () {},
          ),
        ),
        overrides: [
          videoExportServiceProvider.overrideWithValue(
            VideoExportService(
              engine: engine,
              resolveWorkDirectory: () async => workDirectory,
              fadeOutDuration: TrajectoryFadeOut.duration,
            ),
          ),
          videoExportEngineProvider.overrideWithValue(engine),
          exportedVideoDeliveryProvider.overrideWithValue(delivery),
        ],
      );
      _expectNoLayoutException(tester, '영상 저장 설정');

      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(EditorExportSheet)),
      );
      engine.errorToThrow = PlatformException(code: 'render_failed');
      await tester.runAsync(() async {
        unawaited(
          container
              .read(videoExportProvider.notifier)
              .start(createTestExportRequest(), FakeOverlayFrameRasterizer()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      await tester.pump();
      expect(find.text(EditorExportSheet.failedTitle), findsOneWidget);
      _expectNoLayoutException(tester, '영상 저장 실패');
    }

    semantics.dispose();
  });

  testWidgets('편집 화면: 모든 탭, 타구 선택, 옵션 시트 잘림, 삭제 알림, 선 숨기기·위 줄 가득(360폭)·큰 화면', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    {
      await pumpEditorLayout(
        tester,
        screenSize: _screenSize,
        textScaleFactor: _largeTextScaleFactor,
        overrides: [
          appPreferenceStoreProvider.overrideWithValue(
            MemoryAppPreferenceStore(),
          ),
        ],
      );
      _expectNoLayoutException(tester, '편집 빈 상태');
      for (final EditorTab tab in EditorTab.values) {
        await selectEditorTab(tester, tab);
        _expectNoLayoutException(tester, '편집 탭 ${tab.name} (빈 상태)');
        await expectLater(
          tester,
          meetsGuideline(_editorTapTargetGuideline),
          reason: tab.name,
        );
      }

      final EditorNotifier notifier = readEditorContainer(
        tester,
      ).read(editorProvider.notifier);
      notifier.addFlights(<BallFlight>[
        _createFlight(1),
        _createFlight(4, isAuto: false),
      ]);
      notifier.selectFlight(0);
      await tester.pumpAndSettle();
      for (final EditorTab tab in EditorTab.values) {
        await selectEditorTab(tester, tab);
        _expectNoLayoutException(tester, '편집 탭 ${tab.name} (타구 선택)');
        if (_tabsShownWithoutScroll.contains(tab)) {
          _expectOptionSheetNotClipped(tester, tab);
        }
      }
      await expectLater(tester, meetsGuideline(_editorTapTargetGuideline));
      notifier.removeSelectedFlight();
      await tester.pumpAndSettle();
      _expectNoLayoutException(tester, '편집 타구 삭제 직후');
    }
    // 위 줄 가득 + 선 숨기기: 360x800, 큰 화면(440x956)까지
    for (final Size screenSize in <Size>[_narrowScreenSize, _largeScreenSize]) {
      await tester.pumpWidget(const SizedBox());
      await pumpEditorLayout(
        tester,
        screenSize: screenSize,
        textScaleFactor: _largeTextScaleFactor,
        hasAllTopBarActions: true,
        overrides: [
          appPreferenceStoreProvider.overrideWithValue(
            MemoryAppPreferenceStore(),
          ),
        ],
      );
      await tester.tap(
        find.bySemanticsLabel(
          EditorTrajectoryVisibilityButton.hideTrajectoryLabel,
        ),
      );
      await tester.pumpAndSettle();
      for (final EditorTab tab in EditorTab.values) {
        await selectEditorTab(tester, tab);
        _expectNoLayoutException(tester, '위 줄 가득 ${tab.name} $screenSize');
      }
      await expectLater(tester, meetsGuideline(_editorTapTargetGuideline));
      // 치는 순간 지정 (#313): 분석할 영상이 있는 궤적 없음 줄 > 고르기 줄
      final ProviderContainer container = readEditorContainer(tester);
      container.read(autoTrackProvider.notifier).prepare('video.mp4');
      container.read(editorProvider.notifier).closeOptionSheet();
      await tester.pumpAndSettle();
      _expectNoLayoutException(tester, '치는 순간 지정 버튼 $screenSize');
      container.read(impactPickProvider.notifier).startPicking();
      await tester.pumpAndSettle();
      _expectNoLayoutException(tester, '치는 순간 지정 줄 $screenSize');
      await expectLater(tester, meetsGuideline(_editorTapTargetGuideline));
    }

    semantics.dispose();
  });
}
