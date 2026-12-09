import 'dart:async';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/home/presentation/pages/home_page.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import '../analysis_queue/analysis_queue_test_support.dart';
import '../auto_track/auto_track_test_factory.dart';
import '../library/shot_test_factory.dart';
import 'home_page_test_harness.dart';

// 분석이 끝나지 않은 샷 2개 (앱을 열면 오래된 shot_1부터 대기열에)
List<Shot> _createAnalyzingShots() => <Shot>[
  for (int shotNumber = 0; shotNumber < 2; shotNumber++)
    createTestShot(
      id: 'shot_$shotNumber',
      createdAt: DateTime(2026, 12, 4, 15, 21 - shotNumber),
      analysis: ShotAnalysis.requested,
    ),
];

List<AnalysisJob> _readJobs(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(HomePage)),
).read(analysisQueueProvider);

void main() {
  testWidgets('분석 상태 화면 표 (#154): 분석 줄, 칸 대기 표시, 목록 시트 실패 다시 분석', (
    WidgetTester tester,
  ) async {
    final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    await pumpHomePage(
      tester,
      savedShots: _createAnalyzingShots(),
      overrides: createQueueOverrides(service),
    );

    await runRows(<String, FutureOr<void> Function()>{
      '여러 샷이 분석 중이면 영상 고르기 위 한 줄에 순번·단계·진행률, 차례를 기다리는 칸은 시계 표시': () async {
        service.report(0, AutoTrackStage.findingBall, 0.4);
        await tester.pumpAndSettle();

        expect(find.text('분석 중 1/2'), findsOneWidget);
        expect(find.text(' · 공 찾는 중 · 40%'), findsOneWidget);
        expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
        // 줄은 영상 고르기 바로 위
        expect(
          tester.getRect(find.text('분석 중 1/2')).bottom,
          lessThan(tester.getRect(find.text('영상 고르기')).top),
        );
      },
      '실패하면 목록 시트에 사유 한 줄, 다시 분석을 누르면 그 샷이 대기열에 다시 들어감': () async {
        service.fail(0, TimeoutException('read'));
        await tester.pumpAndSettle();
        expect(find.text('실패'), findsOneWidget);

        await tester.tap(find.text('분석 중 2/2'));
        await tester.pumpAndSettle();
        expect(find.text('분석'), findsOneWidget);
        expect(find.text('시간 안에 분석하지 못했어요'), findsOneWidget);

        await tester.tap(find.text('다시 분석'));
        await tester.pumpAndSettle();
        final AnalysisJob retriedJob = _readJobs(
          tester,
        ).firstWhere((AnalysisJob job) => job.shotId == 'shot_1');
        expect(retriedJob.status, AnalysisJobStatus.waiting);
        expect(find.text('대기 · 1번째'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 남은 분석을 끝내 시간 제한 타이머를 남기지 않음 (다 끝나면 시트·분석 줄이 내려감)
        service.complete(1, createTestResult());
        await tester.pumpAndSettle();
        service.complete(2, createTestResult());
        await tester.pumpAndSettle();
        expect(find.text('분석'), findsNothing);
      },
    });
  });
}
