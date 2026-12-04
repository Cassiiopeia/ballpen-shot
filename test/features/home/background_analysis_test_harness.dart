import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../analysis_queue/analysis_queue_test_support.dart';

/// 비동기 후속 처리(저장, 다음 영상 시작)가 끝나도록 양보
Future<void> settleBackgroundWork() async {
  for (int turn = 0; turn < 5; turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 배경 분석 시험 준비: 가짜 분석 서비스·시각, 컨테이너 생성과 읽기
class BackgroundAnalysisHarness {
  QueueFakeAutoTrackService service = QueueFakeAutoTrackService();
  DateTime now = DateTime(2026, 12, 2, 10);

  /// 행마다 새 서비스·시각
  void reset() {
    service = QueueFakeAutoTrackService();
    now = DateTime(2026, 12, 2, 10);
  }

  /// extraOverrides: 앱 밖 분석 시험의 가짜 네이티브·권한 (#152)
  Future<ProviderContainer> createContainer({
    ShotRepository? repository,
    List<Override> extraOverrides = const <Override>[],
  }) async {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        ...createQueueOverrides(service),
        shotRepositoryProvider.overrideWithValue(
          repository ?? MemoryShotRepository(readNow: () => now),
        ),
        isShotLibrarySupportedProvider.overrideWithValue(true),
        ...extraOverrides,
      ],
    );
    addTearDown(container.dispose);
    await container.read(shotLibraryProvider.future);
    container.listen(backgroundAnalysisCoordinatorProvider, (_, _) {});
    await settleBackgroundWork();
    return container;
  }

  BackgroundAnalysisCoordinator readCoordinator(ProviderContainer container) =>
      container.read(backgroundAnalysisCoordinatorProvider);

  Shot readShot(ProviderContainer container, String shotId) =>
      container.read(shotLibraryProvider).requireValue.findShot(shotId)!;

  List<AnalysisJob> readJobs(ProviderContainer container) =>
      container.read(analysisQueueProvider);

  Future<Shot> importVideo(ProviderContainer container) async {
    final Shot? shot = await readCoordinator(
      container,
    ).importVideo(sourceVideoPath: '/cache/swing.mp4', videoAspectRatio: 0.5);
    await settleBackgroundWork();
    return shot!;
  }
}
