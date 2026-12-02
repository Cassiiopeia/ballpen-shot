import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_sheet.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../library/shot_test_factory.dart';
import 'home_page_test_harness.dart';

// 영상 사본 경로를 만들 수 있게 저장 폴더를 정해 둔 메모리 저장소
const String _testStorageRootPath = '/test-storage';

class _RootedMemoryShotRepository extends MemoryShotRepository {
  _RootedMemoryShotRepository({required super.initialIndex});

  @override
  String? get storageRootPath => _testStorageRootPath;
}

/// 읽은 경로를 기록하고 정해 둔 정보(또는 오류)를 돌려주는 가짜 영상 정보 읽기
class _FakeSourceVideoReader implements ExportSourceVideoReader {
  _FakeSourceVideoReader({this.shouldFail = false});

  final bool shouldFail;
  final List<String> readVideoPaths = <String>[];

  @override
  Future<ExportSourceVideoInfo> read(String videoPath) async {
    readVideoPaths.add(videoPath);
    if (shouldFail) throw StateError('unreadable video');
    return const ExportSourceVideoInfo(
      duration: Duration(seconds: 4),
      shortSidePixels: 1080,
      fileBytes: 20 * 1024 * 1024,
    );
  }
}

List<Shot> _createTwoShots() => <Shot>[
  createTestShot(id: 'morning', createdAt: DateTime(2026, 12, 2, 9)),
  createTestShot(id: 'evening', createdAt: DateTime(2026, 12, 2, 19)),
];

Future<void> _pumpLibrary(
  WidgetTester tester,
  _FakeSourceVideoReader reader,
) async {
  final List<Shot> shots = _createTwoShots();
  await pumpHomePage(
    tester,
    savedShots: shots,
    repository: _RootedMemoryShotRepository(
      initialIndex: ShotLibraryIndex(shots: shots),
    ),
    extraOverrides: [exportSourceVideoReaderProvider.overrideWithValue(reader)],
  );
  await tester.tap(find.text('선택'));
  await tester.pumpAndSettle();
}

BsPillButton _findExportButton(WidgetTester tester) =>
    tester.widget<BsPillButton>(find.widgetWithText(BsPillButton, '영상 저장'));

void main() {
  testWidgets('선택 모드: 영상 저장 버튼은 한 개 골랐을 때만 켜짐', (WidgetTester tester) async {
    await _pumpLibrary(tester, _FakeSourceVideoReader());

    expect(find.widgetWithText(BsPillButton, '삭제'), findsOneWidget);
    expect(_findExportButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey<String>('morning')));
    await tester.pumpAndSettle();
    expect(_findExportButton(tester).onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey<String>('evening')));
    await tester.pumpAndSettle();
    expect(_findExportButton(tester).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('한 개 골라 영상 저장 > 선택 모드 종료, 그 샷 영상으로 저장 시트 열림', (
    WidgetTester tester,
  ) async {
    final _FakeSourceVideoReader reader = _FakeSourceVideoReader();
    await _pumpLibrary(tester, reader);

    await tester.tap(find.byKey(const ValueKey<String>('evening')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(BsPillButton, '영상 저장'));
    await tester.pumpAndSettle();

    expect(reader.readVideoPaths, <String>[
      '$_testStorageRootPath/shots/evening.mp4',
    ]);
    expect(find.byType(EditorExportSheet), findsOneWidget);
    expect(find.text(EditorExportSheet.optionsTitle), findsOneWidget);
    expect(find.widgetWithText(BsPillButton, '저장'), findsOneWidget);
    expect(find.text('선택'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('영상 정보를 읽지 못하면 시트 없이 오류 한 줄', (WidgetTester tester) async {
    await _pumpLibrary(tester, _FakeSourceVideoReader(shouldFail: true));

    await tester.tap(find.byKey(const ValueKey<String>('morning')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(BsPillButton, '영상 저장'));
    await tester.pumpAndSettle();

    expect(find.byType(EditorExportSheet), findsNothing);
    expect(find.textContaining('영상을 열 수 없어요'), findsOneWidget);
  });
}
