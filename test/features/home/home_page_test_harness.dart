import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/pages/home_page.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

/// 홈 화면을 메모리 저장소로 띄우고 보관함 읽기·본문 전환이 끝날 때까지 진행
/// (시작 화면 그림이 계속 움직이므로 pumpAndSettle 대신 정해진 시간만 진행)
Future<void> pumpHomePage(
  WidgetTester tester, {
  SwingVideoPicker videoPicker = const SwingVideoPicker(),
  Size screenSize = const Size(375, 667),
  List<Shot> savedShots = const <Shot>[],
  ShotRepository? repository,
  bool isShotLibrarySupported = true,
  List<Override> extraOverrides = const <Override>[],
  double textScaleFactor = 1,
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        shotRepositoryProvider.overrideWithValue(
          repository ??
              MemoryShotRepository(
                initialIndex: ShotLibraryIndex(shots: savedShots),
              ),
        ),
        isShotLibrarySupportedProvider.overrideWithValue(
          isShotLibrarySupported,
        ),
        ...extraOverrides,
      ],
      child: MaterialApp(
        theme: buildBsTheme(),
        // 시스템 글자 배율 (큰 글자 설정 시험용)
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScaleFactor)),
          child: child!,
        ),
        home: HomePage(videoPicker: videoPicker),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

ProviderContainer readHomeContainer(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(HomePage)));
}
