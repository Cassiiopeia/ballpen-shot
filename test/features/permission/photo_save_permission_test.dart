import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
import 'package:ballpen_shot/features/editor/presentation/export/photo_save_denied_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/settings_page.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/permission_settings_section.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

import '../../support/fake_permission.dart';
import '../editor/export/video_export_test_support.dart';

late FakeExportedVideoDelivery _delivery;
late FakeAppSettingsOpener _settingsOpener;

Future<void> _pumpApp(
  WidgetTester tester,
  Widget home,
  List<Override> overrides,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(theme: buildBsTheme(), home: home),
    ),
  );
  await tester.pump();
}

/// 영상 저장 시트 띄움 > 내보내기 완료 (저장 후 동작 기본값 = 갤러리에 저장 자동 실행)
/// deliveryError: 저장 순간 전달이 던질 예외 (OS 제한 재현)
Future<void> _exportWithAccess(
  WidgetTester tester,
  FakePhotoSaveAccess photoSaveAccess, {
  Object? deliveryError,
}) async {
  final Directory workDirectory = Directory.systemTemp.createTempSync(
    'permission_test',
  );
  addTearDown(() => workDirectory.deleteSync(recursive: true));
  final FakeVideoExportEngine engine = FakeVideoExportEngine();
  _delivery = FakeExportedVideoDelivery()..errorToThrow = deliveryError;
  _settingsOpener = FakeAppSettingsOpener();
  await _pumpApp(
    tester,
    Scaffold(
      body: EditorExportSheet(
        sourceVideoBytes: 1024,
        sourceShortSidePixels: 1080,
        onSavePressed: () {},
      ),
    ),
    [
      videoExportServiceProvider.overrideWithValue(
        VideoExportService(
          engine: engine,
          resolveWorkDirectory: () async => workDirectory,
          fadeOutDuration: TrajectoryFadeOut.duration,
        ),
      ),
      videoExportEngineProvider.overrideWithValue(engine),
      exportedVideoDeliveryProvider.overrideWithValue(_delivery),
      photoSaveAccessProvider.overrideWithValue(photoSaveAccess),
      appSettingsOpenerProvider.overrideWithValue(_settingsOpener),
    ],
  );
  final ProviderContainer container = ProviderScope.containerOf(
    tester.element(find.byType(EditorExportSheet)),
  );
  await tester.runAsync(
    () => container
        .read(videoExportProvider.notifier)
        .start(createTestExportRequest(), FakeOverlayFrameRasterizer()),
  );
  await tester.pumpAndSettle();
}

/// 설정 화면을 사진 저장 권한 상태와 함께 띄움
Future<FakePhotoSaveAccess> _pumpSettings(
  WidgetTester tester,
  AppPermissionStatus status, {
  bool isSupported = true,
}) async {
  final FakePhotoSaveAccess photoSaveAccess = FakePhotoSaveAccess(
    status: status,
  );
  _settingsOpener = FakeAppSettingsOpener();
  await _pumpApp(tester, const SettingsPage(), [
    photoSaveAccessProvider.overrideWithValue(photoSaveAccess),
    appSettingsOpenerProvider.overrideWithValue(_settingsOpener),
    isPermissionSettingsSupportedProvider.overrideWithValue(isSupported),
    // 알림 줄은 아직 묻지 않음으로 고정 (상태 값·설정 열기 버튼은 사진 줄 것만)
    notificationAccessProvider.overrideWithValue(FakeNotificationAccess()),
  ]);
  await tester.pumpAndSettle();
  return photoSaveAccess;
}

final Finder _deniedSheetTitle = find.text(PhotoSaveDeniedSheet.title);

void main() {
  testWidgets('사진 저장 권한: 허용·거절·제한 분기와 설정 권한 묶음', (WidgetTester tester) async {
    // 허용: 저장하고 권한 시트 없음
    await _exportWithAccess(tester, FakePhotoSaveAccess());
    expect(_delivery.galleryPaths, hasLength(1));
    expect(_deniedSheetTitle, findsNothing);
    expect(find.text('갤러리에 저장했어요'), findsOneWidget);
    // 담은 뒤에는 저장 버튼이 없음 (같은 영상 중복 저장 방지)
    expect(find.text(BsLabels.saveToGallery), findsNothing);

    // 거절: 저장하지 않고 권한 시트 > 설정 열기
    await tester.pumpWidget(const SizedBox());
    await _exportWithAccess(
      tester,
      FakePhotoSaveAccess(
        status: AppPermissionStatus.notRequested,
        statusAfterRequest: AppPermissionStatus.denied,
      ),
    );
    expect(_delivery.galleryPaths, isEmpty);
    expect(_deniedSheetTitle, findsOneWidget);
    await tester.tap(find.text(BsLabels.openSettings));
    await tester.pumpAndSettle();
    expect(_settingsOpener.openCount, 1);
    expect(_deniedSheetTitle, findsNothing);
    // 시트를 닫아도 완료 화면에 이유가 남음 (조용히 넘기지 않음)
    expect(find.text(EditorExportTexts.photoAccessOffMessage), findsOneWidget);

    // 다시 저장해도 거절이면 시트가 다시 뜸 > 공유하기로 전달
    await tester.runAsync(() async {
      await tester.tap(find.text(BsLabels.saveToGallery));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(_deniedSheetTitle, findsOneWidget);
    await tester.tap(find.text(BsLabels.share).last);
    await tester.pumpAndSettle();
    expect(_delivery.sharedPaths, hasLength(1));

    // 제한: 요청은 허용이지만 저장 순간 OS가 거부해도 같은 시트
    await tester.pumpWidget(const SizedBox());
    await _exportWithAccess(
      tester,
      FakePhotoSaveAccess(),
      deliveryError: const PhotoSaveAccessDeniedException(),
    );
    expect(_deniedSheetTitle, findsOneWidget);

    // 설정: 꺼짐이면 설정 열기, 설정 앱에서 켜고 돌아오면 켜짐
    await tester.pumpWidget(const SizedBox());
    final FakePhotoSaveAccess settingsAccess = await _pumpSettings(
      tester,
      AppPermissionStatus.denied,
    );
    expect(find.text(PermissionSettingsSection.sectionTitle), findsOneWidget);
    expect(find.text(PermissionSettingsSection.deniedLabel), findsOneWidget);
    await tester.ensureVisible(find.text(BsLabels.openSettings));
    await tester.pumpAndSettle();
    await tester.tap(find.text(BsLabels.openSettings));
    expect(_settingsOpener.openCount, 1);
    settingsAccess.status = AppPermissionStatus.granted;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(PermissionSettingsSection.grantedLabel), findsOneWidget);
    expect(find.text(BsLabels.openSettings), findsNothing);

    // 설정: 아직 묻지 않음은 설정 열기 없이 안내 값만
    await tester.pumpWidget(const SizedBox());
    await _pumpSettings(tester, AppPermissionStatus.notRequested);
    expect(
      find.text(PermissionSettingsSection.notRequestedLabel),
      findsOneWidget,
    );
    expect(find.text(BsLabels.openSettings), findsNothing);

    // 웹: 권한 묶음 없음
    await tester.pumpWidget(const SizedBox());
    await _pumpSettings(tester, AppPermissionStatus.denied, isSupported: false);
    expect(find.text(PermissionSettingsSection.sectionTitle), findsNothing);
  });
}
