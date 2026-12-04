import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/home/presentation/pages/home_page.dart';
import 'package:ballpen_shot/features/library/application/shot_deletion_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import '../analysis_queue/analysis_queue_test_support.dart';
import '../auto_track/auto_track_test_factory.dart';
import '../home/home_page_test_harness.dart';
import 'shot_test_factory.dart';

// 같은 날 샷 6개 (격자 2줄, 최신이 앞), hasAnalyzingShot이면 shot_0은 분석이 끝나지 않아 앱을 열면 다시 분석됨
List<Shot> _createSameDayShots({bool hasAnalyzingShot = false}) => <Shot>[
  for (int shotNumber = 0; shotNumber < 6; shotNumber++)
    createTestShot(
      id: 'shot_$shotNumber',
      createdAt: DateTime(2026, 12, 4, 9, 50 - shotNumber),
      analysis: hasAnalyzingShot && shotNumber == 0
          ? ShotAnalysis.requested
          : null,
    ),
];

Finder _findTile(String shotId) => find.byKey(ValueKey<String>(shotId));

ProviderContainer _readContainer(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(HomePage)));

void main() {
  testWidgets('보관함 선택 상호작용 표: 오래 누르기, 끌기 선택, 삭제 되돌리기, 분석 중 삭제', (
    WidgetTester tester,
  ) async {
    QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    Future<void> pumpLibrary({bool hasAnalyzingShot = false}) async {
      await tester.pumpWidget(const SizedBox());
      service = QueueFakeAutoTrackService();
      await pumpHomePage(
        tester,
        savedShots: _createSameDayShots(hasAnalyzingShot: hasAnalyzingShot),
        overrides: createQueueOverrides(service),
      );
    }

    /// 칸을 오래 눌러(햅틱) 손을 떼지 않은 채 다른 칸들 위로 끌기
    Future<void> longPressAndDrag(
      String startShotId,
      List<String> overShotIds,
    ) async {
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(_findTile(startShotId)),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      for (final String shotId in overShotIds) {
        await gesture.moveTo(tester.getCenter(_findTile(shotId)));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await runRows(<String, Future<void> Function()>{
      '칸을 오래 누르면 선택 모드에 들어가며 그 칸이 골라지고, 탭은 고르기를 바꿈': () async {
        await pumpLibrary();
        await longPressAndDrag('shot_2', const <String>[]);
        expect(find.text('1개 선택'), findsOneWidget);
        expect(find.text('완료'), findsOneWidget);
        await tester.tap(_findTile('shot_3'));
        await tester.pumpAndSettle();
        expect(find.text('2개 선택'), findsOneWidget);
        await tester.tap(_findTile('shot_2'));
        await tester.pumpAndSettle();
        expect(find.text('1개 선택'), findsOneWidget);
      },
      '오래 누른 채 끌면 지나간 범위가 모두 골라지고, 되돌아오면 범위가 줄어듦': () async {
        await pumpLibrary();
        await longPressAndDrag('shot_1', const <String>['shot_2', 'shot_4']);
        expect(find.text('4개 선택'), findsOneWidget);
        await longPressAndDrag('shot_5', const <String>['shot_4', 'shot_5']);
        // shot_5에서 시작해 되돌아옴: 이미 고른 칸은 그대로, 새 범위는 shot_5 하나
        expect(find.text('5개 선택'), findsOneWidget);
      },
      '삭제하면 확인 없이 칸이 빠지고 알림의 되돌리기로 원래 자리에 돌아오며, 기간이 지나면 실제로 삭제됨': () async {
        await pumpLibrary();
        await longPressAndDrag('shot_3', const <String>['shot_4']);
        await tester.tap(find.text('삭제'));
        await tester.pumpAndSettle();
        expect(_findTile('shot_3'), findsNothing);
        expect(find.text('샷 2개를 삭제했어요'), findsOneWidget);
        await tester.tap(find.text('되돌리기'));
        await tester.pumpAndSettle();
        expect(_findTile('shot_3'), findsOneWidget);
        expect(_findTile('shot_4'), findsOneWidget);

        await longPressAndDrag('shot_5', const <String>[]);
        await tester.tap(find.text('삭제'));
        await tester.pumpAndSettle();
        await tester.pump(ShotDeletionNotifier.undoWindowDuration);
        await tester.pumpAndSettle();
        expect(find.text('샷 1개를 삭제했어요'), findsNothing);
        expect(
          _readContainer(
            tester,
          ).read(shotLibraryProvider).requireValue.findShot('shot_5'),
          isNull,
        );
      },
      '분석 중인 샷도 고를 수 있고, 삭제하면 그 분석이 취소됨': () async {
        await pumpLibrary(hasAnalyzingShot: true);
        final ProviderContainer container = _readContainer(tester);
        expect(
          container.read(analysisQueueProvider).single.status,
          AnalysisJobStatus.analyzing,
        );
        await longPressAndDrag('shot_0', const <String>[]);
        expect(find.text('1개 선택'), findsOneWidget);
        await tester.tap(find.text('삭제'));
        await tester.pumpAndSettle();
        expect(container.read(analysisQueueProvider), isEmpty);
        expect(service.runs.single.isCancelled, isTrue);
        // 가짜 분석의 시간 제한 타이머 정리 (취소된 실행이라 결과는 버려짐)
        service.complete(0, createTestResult());
        await tester.pump(ShotDeletionNotifier.undoWindowDuration);
        await tester.pumpAndSettle();
      },
    });
  });
}
