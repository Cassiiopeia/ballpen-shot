import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_failure.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_service.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_date_group.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shot_test_factory.dart';

/// 삭제만 실패하는 저장소
class _DeleteFailingRepository extends MemoryShotRepository {
  _DeleteFailingRepository({super.initialIndex});

  @override
  Future<ShotLibraryIndex> deleteShots(Set<String> shotIds) {
    throw StateError('disk error');
  }
}

void main() {
  late DateTime now;

  Future<ProviderContainer> createContainer({
    ShotRepository? repository,
  }) async {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        shotRepositoryProvider.overrideWithValue(
          repository ?? MemoryShotRepository(readNow: () => now),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(shotLibraryProvider.future);
    return container;
  }

  ShotLibraryState readLibrary(ProviderContainer container) =>
      container.read(shotLibraryProvider).requireValue;

  Future<void> saveNewShot(
    ProviderContainer container, {
    ShotContent? content,
  }) {
    return container
        .read(shotLibraryProvider.notifier)
        .saveShot(
          shotId: null,
          sourceVideoPath: '/videos/swing.mp4',
          videoAspectRatio: 9 / 16,
          content: content ?? createTestShotContent(),
        );
  }

  setUp(() => now = DateTime(2026, 12, 2, 10));

  test('처음에는 샷도 기본 스타일도 없음', () async {
    final ProviderContainer container = await createContainer();
    expect(readLibrary(container).shots, isEmpty);
    expect(readLibrary(container).defaultStyle, isNull);
  });

  test('새 샷 저장 > 최신순 목록, 같은 샷 다시 저장 > 개수 그대로 갱신', () async {
    final ProviderContainer container = await createContainer();
    await saveNewShot(container);
    now = DateTime(2026, 12, 2, 11);
    await saveNewShot(container);

    final List<Shot> shots = readLibrary(container).shots;
    expect(shots, hasLength(2));
    expect(shots.first.createdAt, DateTime(2026, 12, 2, 11));

    await container
        .read(shotLibraryProvider.notifier)
        .saveShot(
          shotId: shots.last.id,
          sourceVideoPath: null,
          videoAspectRatio: 9 / 16,
          content: createTestShotContent(isMirrored: true),
        );
    expect(readLibrary(container).shots, hasLength(2));
    expect(readLibrary(container).shots.last.content.isMirrored, isTrue);
  });

  test('새 샷인데 원본 영상 경로가 없으면 예외', () async {
    final ProviderContainer container = await createContainer();
    await expectLater(
      container
          .read(shotLibraryProvider.notifier)
          .saveShot(
            shotId: null,
            sourceVideoPath: null,
            videoAspectRatio: 9 / 16,
            content: createTestShotContent(),
          ),
      throwsStateError,
    );
  });

  test('즐겨찾기 켜고 끄기', () async {
    final ProviderContainer container = await createContainer();
    await saveNewShot(container);
    final String shotId = readLibrary(container).shots.single.id;
    final ShotLibraryNotifier notifier = container.read(
      shotLibraryProvider.notifier,
    );

    await notifier.toggleFavorite(shotId);
    expect(readLibrary(container).shots.single.isFavorite, isTrue);
    await notifier.toggleFavorite(shotId);
    expect(readLibrary(container).shots.single.isFavorite, isFalse);
  });

  test('여러 개 삭제', () async {
    final ProviderContainer container = await createContainer();
    for (var count = 0; count < 3; count++) {
      now = DateTime(2026, 12, 2, 10, count);
      await saveNewShot(container);
    }
    final List<Shot> shots = readLibrary(container).shots;

    await container.read(shotLibraryProvider.notifier).deleteShots(<String>{
      shots[0].id,
      shots[1].id,
    });
    expect(readLibrary(container).shots.single.id, shots[2].id);
  });

  test('삭제가 실패하면 목록 유지', () async {
    final ProviderContainer container = await createContainer(
      repository: _DeleteFailingRepository(
        initialIndex: ShotLibraryIndex(
          shots: <Shot>[
            createTestShot(id: 'kept', createdAt: DateTime(2026, 12, 2)),
          ],
        ),
      ),
    );
    await container.read(shotLibraryProvider.notifier).deleteShots(<String>{
      'kept',
    });
    expect(readLibrary(container).shots.single.id, 'kept');
    // 실패한 변경과 사유가 상태에 남음 (StateError > invalidState)
    final ShotLibraryFailure? lastFailure = readLibrary(container).lastFailure;
    expect(lastFailure?.changeName, 'delete');
    expect(lastFailure?.reason, FailureReason.invalidState);
  });

  test('기본 스타일 저장', () async {
    final ProviderContainer container = await createContainer();
    await container
        .read(shotLibraryProvider.notifier)
        .saveDefaultStyle(trajectoryPresets[2].style);
    expect(readLibrary(container).defaultStyle, trajectoryPresets[2].style);
  });

  group('ShotLibraryService', () {
    const ShotLibraryService libraryService = ShotLibraryService();
    final List<Shot> shots = <Shot>[
      createTestShot(id: 'morning', createdAt: DateTime(2026, 12, 2, 9)),
      createTestShot(
        id: 'yesterday',
        createdAt: DateTime(2026, 12, 1, 23, 59),
        isFavorite: true,
      ),
      createTestShot(id: 'evening', createdAt: DateTime(2026, 12, 2, 19)),
    ];

    test('최신순 정렬', () {
      expect(
        libraryService.sortNewestFirst(shots).map((Shot shot) => shot.id),
        <String>['evening', 'morning', 'yesterday'],
      );
    });

    test('즐겨찾기만 거르기', () {
      expect(libraryService.filterShots(shots, ShotFilter.all), hasLength(3));
      expect(
        libraryService.filterShots(shots, ShotFilter.favorites).single.id,
        'yesterday',
      );
    });

    test('만든 날이 같은 샷끼리 묶음', () {
      final List<ShotDateGroup> dateGroups = libraryService.groupByDate(
        libraryService.sortNewestFirst(shots),
      );
      expect(dateGroups, hasLength(2));
      expect(dateGroups.first.date, DateTime(2026, 12, 2));
      expect(dateGroups.first.shots.map((Shot shot) => shot.id), <String>[
        'evening',
        'morning',
      ]);
      expect(dateGroups.last.shots.single.id, 'yesterday');
    });

    test('날짜 머리글 문구', () {
      expect(
        libraryService.formatDateHeader(DateTime(2026, 12, 2)),
        '12월 2일 (수)',
      );
      expect(
        libraryService.formatDateHeader(DateTime(2026, 1, 4)),
        '1월 4일 (일)',
      );
    });
  });
}
