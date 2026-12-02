import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_grid_tile.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_view.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tile_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../analysis_queue/analysis_queue_test_support.dart';
import '../auto_track/auto_track_test_factory.dart';
import '../library/shot_test_factory.dart';
import 'home_page_test_harness.dart';

/// 여러 영상을 골랐다고 돌려주는 영상 고르기
class _FakeMultiplePicker extends SwingVideoPicker {
  const _FakeMultiplePicker(this.videoPaths);

  final List<String> videoPaths;

  @override
  Future<SwingVideoPickResult> pickAndOpen() async =>
      SwingVideoPickResult.multiple(videoPaths);

  @override
  Future<double?> readVideoAspectRatio(String videoFilePath) async => 9 / 16;
}

Shot _createAnalyzedShot(String id, int hour, ShotAnalysis analysis) =>
    createTestShot(
      id: id,
      createdAt: DateTime(2026, 12, 2, hour),
      content: analysis.pendingFlights.isEmpty
          ? createTestShotContent(points: const <TrajectoryPoint>[])
          : createTestShotContent(),
      analysis: analysis,
    );

/// 상태별 샷 6개: 분석 중이 될 샷, 대기할 샷, 못 찾음, 실패, 후보만, 적용 대기
List<Shot> _createShotsInEveryStatus() => <Shot>[
  _createAnalyzedShot('shot_analyzing', 1, ShotAnalysis.requested),
  _createAnalyzedShot('shot_waiting', 2, ShotAnalysis.requested),
  _createAnalyzedShot(
    'shot_not_found',
    3,
    const ShotAnalysis(status: ShotAnalysisStatus.finished),
  ),
  _createAnalyzedShot(
    'shot_failed',
    4,
    const ShotAnalysis(
      status: ShotAnalysisStatus.failed,
      failureReasonName: 'timeout',
    ),
  ),
  _createAnalyzedShot(
    'shot_possibles',
    5,
    const ShotAnalysis(
      status: ShotAnalysisStatus.finished,
      possibleShotCount: 2,
    ),
  ),
  _createAnalyzedShot(
    'shot_pending_flights',
    6,
    ShotAnalysis(
      status: ShotAnalysisStatus.finished,
      confirmedShotCount: 1,
      pendingFlights: <BallFlight>[BallFlight(points: testTrajectoryPoints)],
    ),
  ),
];

Finder _findBadgeIn(String shotId) => find.descendant(
  of: find.byKey(ValueKey<String>(shotId)),
  matching: find.byType(BsTileBadge),
);

String _readBadgeLabel(WidgetTester tester, String shotId) =>
    tester.widget<BsTileBadge>(_findBadgeIn(shotId)).label;

void main() {
  for (final Size screenSize in const <Size>[Size(375, 667), Size(390, 844)]) {
    testWidgets(
      '${screenSize.width.round()}x${screenSize.height.round()}: 격자 칸이 상태별 딱지를 칸 안에 표시, 넘침 없음',
      (WidgetTester tester) async {
        final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
        await pumpHomePage(
          tester,
          screenSize: screenSize,
          savedShots: _createShotsInEveryStatus(),
          extraOverrides: createQueueOverrides(service),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.byType(ShotGridTile), findsNWidgets(6));
        expect(_readBadgeLabel(tester, 'shot_analyzing'), '0%');
        expect(_readBadgeLabel(tester, 'shot_waiting'), '대기');
        expect(_readBadgeLabel(tester, 'shot_not_found'), '못 찾음');
        expect(_readBadgeLabel(tester, 'shot_failed'), '분석 실패');
        expect(_readBadgeLabel(tester, 'shot_possibles'), '후보 2개');
        expect(_readBadgeLabel(tester, 'shot_pending_flights'), '적용 대기');
        expect(
          find.descendant(
            of: _findBadgeIn('shot_analyzing'),
            matching: find.byType(BsProgressSpinner),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // 딱지는 칸 안, 선택 표시 자리(오른쪽 위)와 겹치지 않음
        for (final Shot shot in _createShotsInEveryStatus()) {
          final Rect tileRect = tester.getRect(
            find.byKey(ValueKey<String>(shot.id)),
          );
          final Rect badgeRect = tester.getRect(_findBadgeIn(shot.id));
          expect(tileRect.contains(badgeRect.topLeft), isTrue);
          expect(tileRect.contains(badgeRect.bottomRight), isTrue);
        }
        await tester.tap(find.text('선택'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);

        service.report(0, AutoTrackStage.findingImpact, 0.42);
        await tester.pump();
        expect(_readBadgeLabel(tester, 'shot_analyzing'), '42%');
        await service.drain(tester.pump);
      },
    );
  }

  testWidgets('분석이 끝나면 딱지가 사라지고 칸에 궤적이 그려지며 다음 샷이 분석됨', (
    WidgetTester tester,
  ) async {
    final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    await pumpHomePage(
      tester,
      savedShots: _createShotsInEveryStatus().sublist(0, 2),
      extraOverrides: createQueueOverrides(service),
    );
    await tester.pump(const Duration(milliseconds: 500));

    service.complete(0, createTestResult(confirmedTimes: const <double>[1]));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(_findBadgeIn('shot_analyzing'), findsNothing);
    expect(_readBadgeLabel(tester, 'shot_waiting'), '0%');
    final Shot analyzedShot = readHomeContainer(
      tester,
    ).read(shotLibraryProvider).requireValue.findShot('shot_analyzing')!;
    expect(analyzedShot.content.flights, hasLength(1));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('shot_analyzing')),
        matching: find.byWidgetPredicate(
          (Widget widget) => widget is CustomPaint && widget.painter != null,
        ),
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
    await service.drain(tester.pump);
  });

  testWidgets('여러 영상을 고르면 바로 샷이 되어 보관함 칸에서 상태를 보이고 분석 현황 패널은 뜨지 않음', (
    WidgetTester tester,
  ) async {
    final QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
    await pumpHomePage(
      tester,
      videoPicker: const _FakeMultiplePicker(<String>[
        '/cache/one.mp4',
        '/cache/two.mp4',
        '/cache/three.mp4',
      ]),
      extraOverrides: createQueueOverrides(service),
    );
    await tester.tap(find.text('영상 고르기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(ShotLibraryView), findsOneWidget);
    expect(find.byType(ShotGridTile), findsNWidgets(3));
    expect(find.text('0%'), findsOneWidget);
    expect(find.text('대기'), findsNWidgets(2));
    expect(find.textContaining('분석 중 1/3'), findsNothing);
    expect(find.text('one.mp4'), findsNothing);
    expect(service.analyzeCallCount, 1);
    expect(find.text('영상 고르기'), findsOneWidget);
    expect(tester.takeException(), isNull);

    service.complete(0, createTestResult());
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('못 찾음'), findsOneWidget);
    expect(find.text('대기'), findsOneWidget);
    await service.drain(tester.pump);
  });
}
