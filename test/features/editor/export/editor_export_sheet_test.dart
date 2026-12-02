import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';

import 'video_export_test_support.dart';

late Directory _workDirectory;
late FakeVideoExportEngine _engine;
late FakeExportedVideoDelivery _delivery;
late FakeOverlayFrameRasterizer _rasterizer;

Future<ProviderContainer> _pumpSheet(WidgetTester tester) async {
  tester.view.physicalSize = const Size(375, 667);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        videoExportServiceProvider.overrideWithValue(
          VideoExportService(
            engine: _engine,
            resolveWorkDirectory: () async => _workDirectory,
            fadeOutDuration: TrajectoryFadeOut.duration,
          ),
        ),
        videoExportEngineProvider.overrideWithValue(_engine),
        exportedVideoDeliveryProvider.overrideWithValue(_delivery),
      ],
      child: MaterialApp(
        theme: buildBsTheme(),
        home: Scaffold(
          body: EditorExportSheet(
            sourceVideoBytes: 100 * 1024 * 1024,
            sourceShortSidePixels: 2160,
            onSavePressed: () {},
          ),
        ),
      ),
    ),
  );
  return ProviderScope.containerOf(
    tester.element(find.byType(EditorExportSheet)),
  );
}

/// 내보내기 시작 (끝을 기다리지 않음, 파일 입출력은 _settleFileIo로 진행)
Future<void> _startExport(
  WidgetTester tester,
  ProviderContainer container,
) async {
  // 실제 이벤트 루프에서 시작해 파일 입출력이 끝나도록 함
  await tester.runAsync(() async {
    unawaited(
      container
          .read(videoExportProvider.notifier)
          .start(createTestExportRequest(), _rasterizer),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump();
}

/// 진짜 이벤트 루프를 잠깐 돌려 파일 입출력을 끝내고 화면 갱신
Future<void> _settleFileIo(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    _workDirectory = Directory.systemTemp.createTempSync('export_sheet_test');
    _engine = FakeVideoExportEngine();
    _delivery = FakeExportedVideoDelivery();
    _rasterizer = FakeOverlayFrameRasterizer();
    addTearDown(() => _workDirectory.deleteSync(recursive: true));
  });

  testWidgets('만드는 중: 진행률과 취소 버튼, 취소 확인 후 취소됨 화면', (WidgetTester tester) async {
    _engine.shouldWaitForCancel = true;
    final ProviderContainer container = await _pumpSheet(tester);
    await _startExport(tester, container);

    expect(find.text(EditorExportSheet.runningTitle), findsOneWidget);
    expect(find.textContaining('%'), findsOneWidget);

    await tester.tap(find.text('취소'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(EditorExportSheet.cancelConfirmTitle), findsOneWidget);
    await tester.tap(find.text(EditorExportSheet.cancelExportLabel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await _settleFileIo(tester);
    await tester.pump();

    expect(find.text(EditorExportSheet.cancelledTitle), findsOneWidget);
    expect(find.text(EditorExportSheet.retryLabel), findsOneWidget);
    expect(_engine.cancelCallCount, 1);
  });

  testWidgets('취소 확인에서 계속 만들기를 고르면 취소하지 않음', (WidgetTester tester) async {
    _engine.shouldWaitForCancel = true;
    final ProviderContainer container = await _pumpSheet(tester);
    await _startExport(tester, container);

    await tester.tap(find.text('취소'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text(EditorExportSheet.keepMakingLabel));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(_engine.cancelCallCount, 0);
    expect(find.text(EditorExportSheet.runningTitle), findsOneWidget);
    // 정리: 남은 합성을 취소로 끝냄
    await tester.runAsync(
      () => container.read(videoExportProvider.notifier).cancel(),
    );
    await _settleFileIo(tester);
  });

  testWidgets('실패: 사유 안내와 다시 시도, 다시 시도하면 완료 화면', (WidgetTester tester) async {
    _engine.errorToThrow = PlatformException(code: 'render_failed');
    final ProviderContainer container = await _pumpSheet(tester);
    await _startExport(tester, container);
    await _settleFileIo(tester);
    await tester.pump();

    expect(find.text(EditorExportSheet.failedTitle), findsOneWidget);
    expect(find.textContaining('영상 변환 중 오류'), findsOneWidget);

    _engine.errorToThrow = null;
    await tester.runAsync(() async {
      unawaited(container.read(videoExportProvider.notifier).retry());
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.pump();

    expect(find.text(EditorExportSheet.completedTitle), findsOneWidget);
  });

  testWidgets('완료: 갤러리에 저장·공유하기 버튼이 전달을 호출하고 알림을 보임', (
    WidgetTester tester,
  ) async {
    final ProviderContainer container = await _pumpSheet(tester);
    await _startExport(tester, container);
    await _settleFileIo(tester);
    await tester.pump();

    // 기본 저장 후 동작(갤러리 저장)이 완료 직후 자동 실행됨
    expect(_delivery.galleryPaths, hasLength(1));
    expect(find.text('갤러리에 저장했어요'), findsOneWidget);
    await tester.tap(find.text(EditorExportSheet.saveToGalleryLabel));
    await tester.pump();
    expect(_delivery.galleryPaths, hasLength(2));

    await tester.tap(find.text(EditorExportSheet.shareLabel));
    await tester.pump();
    expect(_delivery.sharedPaths, hasLength(1));
    expect(
      container.read(videoExportProvider).status,
      VideoExportStatus.completed,
    );
  });

  testWidgets('갤러리 저장 실패: 권한 안내 문구', (WidgetTester tester) async {
    final ProviderContainer container = await _pumpSheet(tester);
    await _startExport(tester, container);
    await _settleFileIo(tester);
    await tester.pump();
    _delivery.errorToThrow = PlatformException(code: 'access_denied');

    await tester.tap(find.text(EditorExportSheet.saveToGalleryLabel));
    await tester.pump();

    expect(find.textContaining('사진 접근 권한'), findsOneWidget);
  });
}
