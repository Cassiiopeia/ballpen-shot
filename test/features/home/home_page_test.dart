import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/pages/home_page.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_trajectory_hero.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 정해 둔 결과를 돌려주는 영상 고르기
class _FakeSwingVideoPicker extends SwingVideoPicker {
  const _FakeSwingVideoPicker(this.pickResult);

  final SwingVideoPickResult pickResult;

  @override
  Future<SwingVideoPickResult> pickAndOpen() async => pickResult;
}

Future<void> _pumpHomePage(
  WidgetTester tester, {
  SwingVideoPicker videoPicker = const SwingVideoPicker(),
  Size screenSize = const Size(375, 667),
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildBsTheme(),
      home: HomePage(videoPicker: videoPicker),
    ),
  );
}

void main() {
  for (final Size screenSize in const <Size>[
    Size(375, 667),
    Size(390, 844),
    Size(430, 932),
  ]) {
    testWidgets('홈 화면 렌더: 넘침 없이 이름·그림 표시, 버튼은 하단 고정 ($screenSize)', (
      WidgetTester tester,
    ) async {
      await _pumpHomePage(tester, screenSize: screenSize);
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('볼펜샷'), findsOneWidget);
      expect(find.byType(HomeTrajectoryHero), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 버튼: 화면 하단 1/4 안, 아래 여백은 화면 가장자리 토큰
      final Rect buttonRect = tester.getRect(find.byType(BsPillButton));
      expect(buttonRect.top, greaterThanOrEqualTo(screenSize.height * 0.75));
      expect(buttonRect.bottom, screenSize.height - BsSpacing.screenEdge);

      // 소개 묶음(그림~소개 글): 버튼 위 영역 가운데
      final double introductionTop = tester
          .getRect(find.byType(HomeTrajectoryHero))
          .top;
      final double introductionBottom = tester
          .getRect(find.text('스윙 영상 위에 공 궤적을 그려요'))
          .bottom;
      final double gapAbove = introductionTop - BsSpacing.screenEdge;
      final double gapBelow =
          buttonRect.top - BsSpacing.lg - introductionBottom;
      expect(gapAbove, greaterThanOrEqualTo(0));
      expect(gapAbove, closeTo(gapBelow, 1));
    });
  }

  testWidgets('영상 열기 실패 > 오류 한 줄 표시, 버튼 유지', (WidgetTester tester) async {
    await _pumpHomePage(
      tester,
      videoPicker: const _FakeSwingVideoPicker(SwingVideoPickResult.failed()),
    );

    await tester.tap(find.text('영상 고르기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('영상을 열 수 없어요'), findsOneWidget);
    expect(find.text('영상 고르기'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('영상 고르기 취소 > 오류 없이 버튼 유지', (WidgetTester tester) async {
    await _pumpHomePage(
      tester,
      videoPicker: const _FakeSwingVideoPicker(
        SwingVideoPickResult.cancelled(),
      ),
    );

    await tester.tap(find.text('영상 고르기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('영상을 열 수 없어요'), findsNothing);
    expect(find.text('영상 고르기'), findsOneWidget);
  });
}
