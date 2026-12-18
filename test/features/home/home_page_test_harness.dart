import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/home/presentation/pages/home_page.dart';
import 'package:ballpen_shot/features/intro/application/intro_gate_notifier.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_permission.dart';

/// 홈 화면을 메모리 저장소로 띄우고 보관함 읽기·본문 전환이 끝날 때까지 진행
/// (시작 화면 그림이 계속 움직이므로 pumpAndSettle 대신 정해진 시간만 진행)
Future<void> pumpHomePage(
  WidgetTester tester, {
  Size screenSize = const Size(375, 667),
  List<Shot> savedShots = const <Shot>[],
  double textScaleFactor = 1,
  List<Override> overrides = const <Override>[],
}) async {
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        shotRepositoryProvider.overrideWithValue(
          MemoryShotRepository(
            initialIndex: ShotLibraryIndex(shots: savedShots),
          ),
        ),
        isShotLibrarySupportedProvider.overrideWithValue(true),
        // 첫 실행 소개는 따로 시험: 홈 시험은 소개를 이미 본 사용자로
        introGateProvider.overrideWith(_AlreadyFinishedIntroGateNotifier.new),
        // 설정 권한 줄이 가장 넓은 상태(꺼짐 + 설정 열기)로 넘침 점검
        photoSaveAccessProvider.overrideWithValue(
          FakePhotoSaveAccess(status: AppPermissionStatus.denied),
        ),
        ...overrides,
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
        home: const HomePage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

class _AlreadyFinishedIntroGateNotifier extends IntroGateNotifier {
  @override
  Future<IntroGate> build() async => IntroGate.hide;
}
