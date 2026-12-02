import 'package:ballpen_shot/features/home/presentation/widgets/home_trajectory_hero.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_grid_tile.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_view.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../home/home_page_test_harness.dart';
import 'shot_test_factory.dart';

/// 12월 2일 2개(하나는 즐겨찾기) + 12월 1일 1개
List<Shot> _createThreeShots() => <Shot>[
  createTestShot(id: 'second_morning', createdAt: DateTime(2026, 12, 2, 9)),
  createTestShot(
    id: 'second_evening',
    createdAt: DateTime(2026, 12, 2, 19),
    isFavorite: true,
  ),
  createTestShot(id: 'first', createdAt: DateTime(2026, 12, 1, 12)),
];

List<Shot> _readSavedShots(WidgetTester tester) =>
    readHomeContainer(tester).read(shotLibraryProvider).requireValue.shots;

void main() {
  testWidgets('샷이 없으면 시작 화면 유지', (WidgetTester tester) async {
    await pumpHomePage(tester);

    expect(find.byType(HomeTrajectoryHero), findsOneWidget);
    expect(find.byType(ShotLibraryView), findsNothing);
    expect(find.text('영상 고르기'), findsOneWidget);
  });

  testWidgets('저장할 수 없는 환경(웹)에서는 샷이 있어도 시작 화면', (WidgetTester tester) async {
    await pumpHomePage(
      tester,
      savedShots: _createThreeShots(),
      isShotLibrarySupported: false,
    );

    expect(find.byType(HomeTrajectoryHero), findsOneWidget);
    expect(find.byType(ShotLibraryView), findsNothing);
  });

  testWidgets('샷이 있으면 3열 격자와 날짜 묶음 머리글(날짜 + 개수)', (WidgetTester tester) async {
    await pumpHomePage(tester, savedShots: _createThreeShots());

    expect(find.byType(HomeTrajectoryHero), findsNothing);
    expect(find.byType(ShotGridTile), findsNWidgets(3));
    expect(find.text('12월 2일 (수)'), findsOneWidget);
    expect(find.text('12월 1일 (화)'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    // 날짜 묶음은 최신 날짜가 위, 같은 날 안에서는 최신 샷이 왼쪽
    expect(
      tester.getTopLeft(find.text('12월 2일 (수)')).dy,
      lessThan(tester.getTopLeft(find.text('12월 1일 (화)')).dy),
    );
    final Rect eveningRect = tester.getRect(
      find.byKey(const ValueKey<String>('second_evening')),
    );
    final Rect morningRect = tester.getRect(
      find.byKey(const ValueKey<String>('second_morning')),
    );
    expect(eveningRect.top, morningRect.top);
    expect(eveningRect.left, lessThan(morningRect.left));
    // 3열: 칸 폭이 화면 폭의 1/3 안쪽
    expect(eveningRect.width, lessThan(375 / 3));
    expect(eveningRect.width, greaterThan(375 / 4));

    // 즐겨찾기한 칸에만 별 (칩의 별 1개 + 칸의 별 1개)
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(2));
  });

  for (final Size screenSize in const <Size>[
    Size(375, 667),
    Size(390, 844),
    Size(430, 932),
  ]) {
    testWidgets('보관함 $screenSize: 넘침 없음, 주 버튼 하단 여백은 시작 화면과 동일', (
      WidgetTester tester,
    ) async {
      await pumpHomePage(
        tester,
        screenSize: screenSize,
        savedShots: <Shot>[
          for (var count = 0; count < 14; count++)
            createTestShot(
              id: 'shot_$count',
              createdAt: DateTime(2026, 12, 1 + count ~/ 5, 10, count),
              isFavorite: count.isEven,
              videoAspectRatio: count % 3 == 0 ? 16 / 9 : 9 / 16,
            ),
        ],
      );
      expect(tester.takeException(), isNull);

      final Rect buttonRect = tester.getRect(
        find.widgetWithText(BsPillButton, '영상 고르기'),
      );
      expect(buttonRect.bottom, screenSize.height - BsSpacing.screenEdge);

      // 선택 모드, 즐겨찾기 거르기에서도 넘침 없음
      await tester.tap(find.text('선택'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ShotGridTile).first);
      await tester.tap(find.widgetWithText(BsFilterChip, '즐겨찾기'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('즐겨찾기 칩 > 즐겨찾기한 샷만, 전체 칩 > 모두', (WidgetTester tester) async {
    await pumpHomePage(tester, savedShots: _createThreeShots());

    await tester.tap(find.widgetWithText(BsFilterChip, '즐겨찾기'));
    await tester.pumpAndSettle();
    expect(find.byType(ShotGridTile), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('second_evening')),
      findsOneWidget,
    );
    expect(find.text('12월 1일 (화)'), findsNothing);

    await tester.tap(find.widgetWithText(BsFilterChip, '전체'));
    await tester.pumpAndSettle();
    expect(find.byType(ShotGridTile), findsNWidgets(3));
  });

  testWidgets('즐겨찾기한 샷이 없으면 한 줄 안내', (WidgetTester tester) async {
    await pumpHomePage(
      tester,
      savedShots: <Shot>[
        createTestShot(id: 'plain', createdAt: DateTime(2026, 12, 2)),
      ],
    );

    await tester.tap(find.widgetWithText(BsFilterChip, '즐겨찾기'));
    await tester.pumpAndSettle();
    expect(find.byType(ShotGridTile), findsNothing);
    expect(find.text('즐겨찾기한 샷이 없어요'), findsOneWidget);
  });

  testWidgets('선택 > 칸 고르기(개수 표시) > 삭제 확인 > 고른 샷만 삭제', (
    WidgetTester tester,
  ) async {
    await pumpHomePage(tester, savedShots: _createThreeShots());

    await tester.tap(find.text('선택'));
    await tester.pumpAndSettle();
    expect(find.text('0개 선택'), findsOneWidget);
    expect(find.text('영상 고르기'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('second_evening')));
    await tester.tap(find.byKey(const ValueKey<String>('first')));
    await tester.pumpAndSettle();
    expect(find.text('2개 선택'), findsOneWidget);
    expect(
      tester
          .widgetList<BsSelectionMark>(find.byType(BsSelectionMark))
          .where((BsSelectionMark mark) => mark.isSelected),
      hasLength(2),
    );

    // 다시 누르면 풀림
    await tester.tap(find.byKey(const ValueKey<String>('first')));
    await tester.pumpAndSettle();
    expect(find.text('1개 선택'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('first')));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(BsPillButton, '삭제'));
    await tester.pumpAndSettle();
    expect(find.text('샷 2개를 삭제할까요?'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(BsConfirmDialog),
        matching: find.text('삭제'),
      ),
    );
    await tester.pumpAndSettle();

    expect(_readSavedShots(tester).single.id, 'second_morning');
    expect(find.byType(ShotGridTile), findsOneWidget);
    expect(find.text('영상 고르기'), findsOneWidget);
    expect(find.text('선택'), findsOneWidget);
  });

  testWidgets('삭제 확인에서 취소하면 그대로, 선택 "취소"로 선택 모드 종료', (
    WidgetTester tester,
  ) async {
    await pumpHomePage(tester, savedShots: _createThreeShots());

    await tester.tap(find.text('선택'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('first')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(BsPillButton, '삭제'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BsConfirmDialog),
        matching: find.text('취소'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_readSavedShots(tester), hasLength(3));
    expect(find.text('1개 선택'), findsOneWidget);

    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.text('보관함'), findsOneWidget);
    expect(find.text('영상 고르기'), findsOneWidget);
  });

  testWidgets('고른 샷이 없으면 삭제 버튼 비활성', (WidgetTester tester) async {
    await pumpHomePage(tester, savedShots: _createThreeShots());

    await tester.tap(find.text('선택'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(BsPillButton, '삭제'));
    await tester.pumpAndSettle();
    expect(find.byType(BsConfirmDialog), findsNothing);
  });

  testWidgets('마지막 샷까지 삭제하면 시작 화면으로', (WidgetTester tester) async {
    await pumpHomePage(
      tester,
      savedShots: <Shot>[
        createTestShot(id: 'only', createdAt: DateTime(2026, 12, 2)),
      ],
    );

    await tester.tap(find.text('선택'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ShotGridTile));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(BsPillButton, '삭제'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BsConfirmDialog),
        matching: find.text('삭제'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(HomeTrajectoryHero), findsOneWidget);
    expect(find.byType(ShotLibraryView), findsNothing);
  });

  testWidgets('샷 영상을 열 수 없으면 오류 한 줄, 보관함 유지', (WidgetTester tester) async {
    await pumpHomePage(tester, savedShots: _createThreeShots());

    await tester.tap(find.byKey(const ValueKey<String>('first')));
    await tester.pumpAndSettle();

    expect(find.textContaining('영상을 열 수 없어요'), findsOneWidget);
    expect(find.byType(ShotGridTile), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });
}
