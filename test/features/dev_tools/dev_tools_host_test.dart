import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/app/ballpen_shot_app.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_host.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';

const String _buttonLabel = DevToolsHost.buttonSemanticLabel;

/// 호스트만 단독으로 띄움 (isVisible 을 직접 지정)
Future<void> _pumpHost(WidgetTester tester, {required bool isVisible}) async {
  tester.view.physicalSize = const Size(375, 667);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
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
        builder: (BuildContext context, Widget? child) => DevToolsHost(
          navigatorKey: navigatorKey,
          isVisible: isVisible,
          child: child!,
        ),
        home: const Scaffold(body: Text('본문')),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('노출 조건 충족(테스트 빌드): 플로팅 버튼이 뜸', (WidgetTester tester) async {
    await _pumpHost(tester, isVisible: true);
    expect(find.bySemanticsLabel(_buttonLabel), findsOneWidget);
    expect(find.text('본문'), findsOneWidget);
  });

  testWidgets('노출 조건 미충족(운영 빌드): 버튼 없음, 본문만', (WidgetTester tester) async {
    await _pumpHost(tester, isVisible: false);
    expect(find.bySemanticsLabel(_buttonLabel), findsNothing);
    expect(find.text('본문'), findsOneWidget);
  });

  testWidgets('실제 앱 (디버그 시험 실행, 표시 요청 없음): 버튼 없음', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shotRepositoryProvider.overrideWithValue(MemoryShotRepository()),
          isShotLibrarySupportedProvider.overrideWithValue(false),
        ],
        child: const BallpenShotApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.bySemanticsLabel(_buttonLabel), findsNothing);
  });

  testWidgets('버튼을 누르면 시트가 열리고 탭 4개가 보임', (WidgetTester tester) async {
    await _pumpHost(tester, isVisible: true);
    await tester.tap(find.bySemanticsLabel(_buttonLabel));
    await tester.pumpAndSettle();
    for (final String tabLabel in <String>['진단', '분석', 'E2E', '상황']) {
      expect(find.bySemanticsLabel(tabLabel), findsOneWidget, reason: tabLabel);
    }
    expect(find.text('빌드'), findsOneWidget);
    // 시트가 열려 있는 동안 버튼은 숨김
    expect(find.bySemanticsLabel(_buttonLabel), findsNothing);
  });

  testWidgets('분석 탭 토글: 디버그 모드를 켜고 끔', (WidgetTester tester) async {
    await _pumpHost(tester, isVisible: true);
    await tester.tap(find.bySemanticsLabel(_buttonLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('분석'));
    await tester.pumpAndSettle();
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(DevToolsHost, skipOffstage: false)),
    );
    expect(container.read(isDebugModeEnabledProvider), isFalse);

    await tester.tap(find.bySemanticsLabel('분석 판단값 표시'));
    await tester.pumpAndSettle();
    expect(container.read(isDebugModeEnabledProvider), isTrue);
  });

  testWidgets('상황 흉내를 켜면 버튼에 점 표시, 끄면 사라짐', (WidgetTester tester) async {
    await _pumpHost(tester, isVisible: true);
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(DevToolsHost)),
    );
    BoxDecoration? dotDecoration() => tester
        .widgetList<Container>(find.byType(Container))
        .map((Container container) => container.decoration)
        .whereType<BoxDecoration>()
        .where(
          (BoxDecoration decoration) => decoration.shape == BoxShape.circle,
        )
        .firstOrNull;
    final BoxDecoration? before = dotDecoration();

    container
        .read(devSimulationProvider.notifier)
        .update(
          (DevSimulation current) =>
              current.copyWith(isSaveFailureSimulated: true),
        );
    await tester.pump();
    final int dotCountOn = tester
        .widgetList<Container>(find.byType(Container))
        .where(
          (Container widget) =>
              (widget.decoration as BoxDecoration?)?.shape == BoxShape.circle,
        )
        .length;
    container
        .read(devSimulationProvider.notifier)
        .update(
          (DevSimulation current) =>
              current.copyWith(isSaveFailureSimulated: false),
        );
    await tester.pump();
    final int dotCountOff = tester
        .widgetList<Container>(find.byType(Container))
        .where(
          (Container widget) =>
              (widget.decoration as BoxDecoration?)?.shape == BoxShape.circle,
        )
        .length;
    expect(before, isNull);
    expect(dotCountOn, dotCountOff + 1);
  });
}
