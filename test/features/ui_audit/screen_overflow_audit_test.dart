import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_host.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_flight_list_sheet.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../editor/editor_layout_test_harness.dart';
import '../editor/export/video_export_test_support.dart';
import '../home/home_page_test_harness.dart';
import '../library/shot_test_factory.dart';

// 화면 크기 3종 x 큰 글자(1.3배)에서 주요 화면의 넘침(overflow)·예외 없음을 고정
const List<Size> _screenSizes = <Size>[
  Size(375, 667),
  Size(390, 844),
  Size(430, 932),
];
// 시스템 글자 크기를 크게 키운 경우
const double _largeTextScaleFactor = 1.3;

/// 넘침·레이아웃 예외가 없는지 (Flutter는 overflow를 예외로 던짐)
void _expectNoLayoutException(WidgetTester tester, String reason) {
  expect(tester.takeException(), isNull, reason: reason);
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
  for (final Size screenSize in _screenSizes) {
    group('화면 $screenSize, 글자 1.3배', () {
      testWidgets('시작 화면', (WidgetTester tester) async {
        await pumpHomePage(
          tester,
          screenSize: screenSize,
          textScaleFactor: _largeTextScaleFactor,
        );
        expect(find.text('영상 고르기'), findsOneWidget);
        _expectNoLayoutException(tester, '시작 화면');
      });

      testWidgets('보관함: 분석 상태 딱지 전부, 선택 모드', (WidgetTester tester) async {
        await pumpHomePage(
          tester,
          screenSize: screenSize,
          savedShots: _createShotsInEveryAnalysisState(),
          textScaleFactor: _largeTextScaleFactor,
        );
        for (final String badgeLabel in <String>[
          '못 찾음',
          '분석 실패',
          '적용 대기',
          '후보 12개',
        ]) {
          expect(find.text(badgeLabel), findsOneWidget, reason: badgeLabel);
        }
        _expectNoLayoutException(tester, '보관함');

        await tester.tap(find.text('선택'));
        await tester.pumpAndSettle();
        _expectNoLayoutException(tester, '보관함 선택 모드');
        await tester.tap(find.byKey(const ValueKey<String>('plain')));
        await tester.pumpAndSettle();
        _expectNoLayoutException(tester, '보관함 1개 선택');
      });

      testWidgets('확인 대화상자: 긴 제목과 본문', (WidgetTester tester) async {
        await _pumpWidgetOnScreen(
          tester,
          screenSize,
          Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => showBsConfirmDialog(
                context: context,
                title: '저장하지 못했어요. 다시 시도할까요?',
                message: '저장된 샷과 영상 사본이 모두 삭제돼요.',
                confirmLabel: '다시 시도',
                cancelLabel: '계속 편집',
                isDestructive: true,
              ),
              child: const Text('열기'),
            ),
          ),
        );
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();
        expect(find.text('다시 시도'), findsOneWidget);
        _expectNoLayoutException(tester, '확인 대화상자');
      });

      testWidgets('설정과 의견 보내기', (WidgetTester tester) async {
        await pumpHomePage(
          tester,
          screenSize: screenSize,
          textScaleFactor: _largeTextScaleFactor,
        );
        await tester.tap(find.bySemanticsLabel('설정'));
        await tester.pumpAndSettle();
        expect(find.text('앱 버전'), findsOneWidget);
        _expectNoLayoutException(tester, '설정');

        await tester.tap(find.text('의견 보내기'));
        await tester.pumpAndSettle();
        expect(find.text('메일 보내기'), findsOneWidget);
        _expectNoLayoutException(tester, '의견 보내기');

        await tester.enterText(find.byType(TextField), '긴 의견 ' * 40);
        await tester.pumpAndSettle();
        _expectNoLayoutException(tester, '의견 보내기 긴 입력');
      });

      testWidgets('편집 화면: 모든 탭, 타구 선택, 삭제 알림', (WidgetTester tester) async {
        await pumpEditorLayout(
          tester,
          screenSize: screenSize,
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
        }
        notifier.removeSelectedFlight();
        await tester.pumpAndSettle();
        _expectNoLayoutException(tester, '편집 타구 삭제 직후');
      });

      testWidgets('타구 고르기 시트', (WidgetTester tester) async {
        await _pumpWidgetOnScreen(
          tester,
          screenSize,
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
      });

      testWidgets('개발자 도구 시트: 탭 4개', (WidgetTester tester) async {
        final GlobalKey<NavigatorState> navigatorKey =
            GlobalKey<NavigatorState>();
        tester.view.physicalSize = screenSize;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferenceStoreProvider.overrideWithValue(
                MemoryAppPreferenceStore(),
              ),
              shotRepositoryProvider.overrideWithValue(MemoryShotRepository()),
            ],
            child: MaterialApp(
              theme: buildBsTheme(),
              navigatorKey: navigatorKey,
              builder: (BuildContext context, Widget? child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(_largeTextScaleFactor),
                ),
                child: DevToolsHost(
                  navigatorKey: navigatorKey,
                  isVisible: true,
                  child: child!,
                ),
              ),
              home: const Scaffold(body: Text('본문')),
            ),
          ),
        );
        await tester.pump();
        _expectNoLayoutException(tester, '개발자 도구 버튼');
        await tester.tap(
          find.bySemanticsLabel(DevToolsHost.buttonSemanticLabel),
        );
        await tester.pumpAndSettle();
        for (final String tabLabel in <String>['진단', '분석', 'E2E', '상황']) {
          await tester.tap(find.bySemanticsLabel(tabLabel));
          await tester.pumpAndSettle();
          _expectNoLayoutException(tester, '개발자 도구 $tabLabel 탭');
        }
      });

      testWidgets('영상 저장 시트: 설정, 실패', (WidgetTester tester) async {
        final Directory workDirectory = Directory.systemTemp.createTempSync(
          'ui_audit_export',
        );
        addTearDown(() => workDirectory.deleteSync(recursive: true));
        final FakeVideoExportEngine engine = FakeVideoExportEngine();
        final FakeExportedVideoDelivery delivery = FakeExportedVideoDelivery();
        await _pumpWidgetOnScreen(
          tester,
          screenSize,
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
      });
    });
  }

  // 터치 영역 44pt 미만 점검 (iOS 기준, 화면 폭이 가장 좁은 크기)
  group('터치 영역 44pt', () {
    const Size narrowScreen = Size(375, 667);

    testWidgets('시작 화면', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpHomePage(tester, screenSize: narrowScreen);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('보관함', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpHomePage(
        tester,
        screenSize: narrowScreen,
        savedShots: _createShotsInEveryAnalysisState(),
      );
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('편집 화면 모든 탭', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpEditorLayout(
        tester,
        screenSize: narrowScreen,
        overrides: [
          appPreferenceStoreProvider.overrideWithValue(
            MemoryAppPreferenceStore(),
          ),
        ],
      );
      for (final EditorTab tab in EditorTab.values) {
        await selectEditorTab(tester, tab);
        await expectLater(
          tester,
          meetsGuideline(iOSTapTargetGuideline),
          reason: tab.name,
        );
      }
      semantics.dispose();
    });

    testWidgets('편집 화면 타구 선택 상태 (동작 줄)', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpEditorLayout(
        tester,
        screenSize: narrowScreen,
        overrides: [
          appPreferenceStoreProvider.overrideWithValue(
            MemoryAppPreferenceStore(),
          ),
        ],
      );
      final EditorNotifier notifier = readEditorContainer(
        tester,
      ).read(editorProvider.notifier);
      notifier.addFlights(<BallFlight>[_createFlight(1)]);
      notifier.selectFlight(0);
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('설정과 의견 보내기', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await pumpHomePage(tester, screenSize: narrowScreen);
      await tester.tap(find.bySemanticsLabel('설정'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await tester.tap(find.text('의견 보내기'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });
  });
}
