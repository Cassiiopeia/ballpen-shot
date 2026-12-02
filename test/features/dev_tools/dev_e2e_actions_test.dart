import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/dev_tools/application/dev_e2e_actions.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_e2e_inputs.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';

/// 입력 영상 폴더를 임시 폴더로 바꾼 컨테이너 (메모리 보관함)
Future<ProviderContainer> _createContainer({
  required bool hasInputVideo,
}) async {
  final Directory directory = await Directory.systemTemp.createTemp('e2e_in');
  addTearDown(() => directory.delete(recursive: true));
  if (hasInputVideo) {
    await File(
      '${directory.path}/sample.mp4',
    ).writeAsString('not a real video');
  }
  final ProviderContainer container = ProviderContainer(
    overrides: [
      shotRepositoryProvider.overrideWithValue(MemoryShotRepository()),
      devE2eInputDirectoryResolverProvider.overrideWithValue(
        () async => directory,
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(shotLibraryProvider.future);
  return container;
}

void main() {
  test('예시 샷 채우기: 상태 5종 분석 기록, 비우기: 모두 삭제', () async {
    final ProviderContainer container = await _createContainer(
      hasInputVideo: true,
    );
    final DevE2eActions actions = container.read(devE2eActionsProvider);

    expect(await actions.fillExampleShots(), isTrue);
    final List<Shot> shots = container.read(shotLibraryProvider).value!.shots;
    expect(shots, hasLength(DevExampleShotKind.values.length));
    final List<ShotAnalysisStatus?> statuses = <ShotAnalysisStatus?>[
      for (final Shot shot in shots) shot.analysis?.status,
    ];
    expect(
      statuses.where((status) => status == ShotAnalysisStatus.pending),
      hasLength(1),
    );
    expect(
      statuses.where((status) => status == ShotAnalysisStatus.failed),
      hasLength(1),
    );
    expect(
      statuses.where((status) => status == ShotAnalysisStatus.finished),
      hasLength(3),
    );
    expect(
      shots.where(
        (Shot shot) => (shot.analysis?.pendingFlights ?? []).isNotEmpty,
      ),
      hasLength(1),
    );

    expect(await actions.clearLibrary(), shots.length);
    expect(container.read(shotLibraryProvider).value!.shots, isEmpty);
  });

  test('입력 영상이 없으면 예시 샷을 만들지 않음', () async {
    final ProviderContainer container = await _createContainer(
      hasInputVideo: false,
    );
    expect(
      await container.read(devE2eActionsProvider).fillExampleShots(),
      isFalse,
    );
    expect(container.read(shotLibraryProvider).value!.shots, isEmpty);
  });
}
