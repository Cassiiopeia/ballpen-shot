import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/features/library/application/file_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_extractor.dart';
import 'package:ballpen_shot/features/library/application/shot_video_color_converter.dart';
import 'package:ballpen_shot/features/library/application/shot_video_info_reader.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';
import 'package:ballpen_shot/features/settings/application/app_storage_scanner.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/video_import/application/temporary_video_copies.dart';
import 'package:flutter_test/flutter_test.dart';

import '../trajectory/camera_motion_test_factory.dart';
import 'shot_test_factory.dart';
import '../../support/table_test_runner.dart';

/// 정해 둔 대로 동작하는 미리보기 추출: 파일 쓰기, 없음, 예외
enum _ExtractBehavior { writesFile, returnsFalse, throwsError }

class _FakeThumbnailExtractor implements ShotThumbnailExtractor {
  _ExtractBehavior behavior = _ExtractBehavior.writesFile;

  // 추출 요청 시각 기록
  final List<Duration> requestedFrameTimes = <Duration>[];

  @override
  Future<bool> extractThumbnail({
    required String videoPath,
    required String thumbnailPath,
    required Duration frameTime,
  }) async {
    requestedFrameTimes.add(frameTime);
    switch (behavior) {
      case _ExtractBehavior.writesFile:
        await File(thumbnailPath).writeAsBytes(<int>[1, 2, 3]);
        return true;
      case _ExtractBehavior.returnsFalse:
        return false;
      case _ExtractBehavior.throwsError:
        throw StateError('no frame');
    }
  }
}

/// HDR 변환 흉내: 변환하면 [5, 5] 사본을 쓰고 true, 아니면 false
class _FakeVideoColorConverter implements ShotVideoColorConverter {
  _FakeVideoColorConverter({required this.isHdr});

  final bool isHdr;

  @override
  Future<bool> convertToSdr({
    required String sourcePath,
    required String outputPath,
  }) async {
    if (!isHdr) return false;
    await File(outputPath).writeAsBytes(<int>[5, 5]);
    return true;
  }
}

/// 정해 둔 영상 정보를 돌려주는 읽기 (null이면 예외)
class _FakeVideoInfoReader implements ShotVideoInfoReader {
  _FakeVideoInfoReader(this.videoInfo);

  final ShotVideoInfo? videoInfo;

  @override
  Future<ShotVideoInfo> readVideoInfo(String videoPath) async =>
      videoInfo ?? (throw StateError('no metadata'));
}

/// 가득 찬 저장 공간 흉내: 직전 정상본이 있는 동안 색인 임시 파일을 못 씀
class _FullDiskFile implements File {
  _FullDiskFile(this.path);

  @override
  final String path;

  @override
  Directory get parent => Directory(path).parent;

  @override
  Future<bool> exists() async => false;

  @override
  Future<File> writeAsString(
    String contents, {
    FileMode mode = FileMode.write,
    Encoding encoding = utf8,
    bool flush = false,
  }) async => throw FileSystemException(
    'write failed',
    path,
    const OSError('No space left on device', 28),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory documentsDirectory;
  late File sourceVideo;
  late _FakeThumbnailExtractor thumbnailExtractor;
  late DateTime now;

  FileShotRepository createRepository() => FileShotRepository(
    resolveDocumentsDirectory: () async => documentsDirectory,
    thumbnailExtractor: thumbnailExtractor,
    readNow: () => now,
  );

  File resolveFile(String relativePath) =>
      File('${documentsDirectory.path}/$relativePath');

  File readIndexFile() => resolveFile(
    '${FileShotRepository.shotsDirectoryName}/${FileShotRepository.indexFileName}',
  );

  Future<void> resetFixture() async {
    final Directory temporaryDirectory = await Directory.systemTemp.createTemp(
      'ballpen_shot_test_',
    );
    addTearDown(() => temporaryDirectory.delete(recursive: true));
    documentsDirectory = Directory('${temporaryDirectory.path}/documents');
    await documentsDirectory.create();
    sourceVideo = File('${temporaryDirectory.path}/Swing Clip.MOV');
    await sourceVideo.writeAsBytes(<int>[9, 8, 7, 6]);
    thumbnailExtractor = _FakeThumbnailExtractor();
    now = DateTime(2026, 12, 2, 10);
  }

  testRows(
    '파일 저장소 수명 표: 만들기, 재시작 뒤 읽기, 갱신, 즐겨찾기, 삭제',
    <String, FutureOr<void> Function()>{
      '만들기: 영상 사본·미리보기·색인을 남기고 상대 경로로 기록': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final ShotLibraryIndex index = await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        );
        final Shot shot = index.shots.single;

        expect(shot.videoRelativePath, 'shots/${shot.id}.mov');
        expect(shot.thumbnailRelativePath, 'shots/${shot.id}.jpg');
        expect(shot.createdAt, now);
        expect(await resolveFile(shot.videoRelativePath).readAsBytes(), <int>[
          9,
          8,
          7,
          6,
        ]);
        expect(await resolveFile(shot.thumbnailRelativePath!).exists(), isTrue);
        expect(await sourceVideo.exists(), isTrue);

        // 색인 파일: 절대 경로 없음, 스키마 버전 있음, 임시 파일 없음
        final String indexText = await readIndexFile().readAsString();
        expect(indexText.contains(documentsDirectory.path), isFalse);
        expect(
          (jsonDecode(indexText) as Map<String, Object?>)['schemaVersion'],
          ShotLibraryIndex.currentSchemaVersion,
        );
        expect(
          await File(
            '${readIndexFile().path}${AtomicFileWriter.temporaryFileSuffix}',
          ).exists(),
          isFalse,
        );
      },
      '미리보기 없이 저장된 샷: 다시 열 때 보충 (#433)': () async {
        await resetFixture();
        thumbnailExtractor.behavior = _ExtractBehavior.returnsFalse;
        await createRepository().createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        );
        thumbnailExtractor.behavior = _ExtractBehavior.writesFile;
        final Shot shot = (await createRepository().loadIndex()).shots.single;

        expect(shot.thumbnailRelativePath, 'shots/${shot.id}.jpg');
        expect(await resolveFile(shot.thumbnailRelativePath!).exists(), isTrue);
      },
      '만들기: 영상 정보를 함께 기록, 읽기 실패면 정보 없이 저장 (#216)': () async {
        await resetFixture();
        const ShotVideoInfo videoInfo = ShotVideoInfo(
          duration: Duration(seconds: 24),
          widthPixels: 1080,
          heightPixels: 1920,
          framesPerSecond: 60,
          fileBytes: 4,
        );
        for (final ShotVideoInfo? readVideoInfo in <ShotVideoInfo?>[
          videoInfo,
          null,
        ]) {
          final ShotLibraryIndex index =
              await FileShotRepository(
                resolveDocumentsDirectory: () async => documentsDirectory,
                thumbnailExtractor: thumbnailExtractor,
                videoInfoReader: _FakeVideoInfoReader(readVideoInfo),
                readNow: () => now,
              ).createShot(
                sourceVideoPath: sourceVideo.path,
                videoAspectRatio: 0.5625,
                content: createTestShotContent(),
              );
          expect(index.shots.last.videoInfo, readVideoInfo);
        }
      },
      '새 저장소로 다시 읽으면 저장한 내용 그대로 (앱 재시작)': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 1.5,
          content: createTestShotContent(isMirrored: true),
        );
        await repository.saveDefaultStyle(trajectoryPresets[3].style);

        final ShotLibraryIndex reloaded = await createRepository().loadIndex();
        final Shot shot = reloaded.shots.single;
        expect(shot.videoAspectRatio, 1.5);
        expect(shot.content.points, testTrajectoryPoints);
        expect(shot.content.style, trajectoryPresets.first.style);
        expect(shot.content.isMirrored, isTrue);
        expect(reloaded.defaultStyle, trajectoryPresets[3].style);
      },
      '갱신: 같은 샷의 편집 내용만 바뀌고 만든 시각·즐겨찾기·파일은 유지': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final Shot created = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single;
        await repository.setFavorite(created.id, isFavorite: true);

        now = DateTime(2026, 12, 3, 9);
        final ShotLibraryIndex index = await repository.updateShot(
          created.id,
          (Shot latestShot, DateTime now) => latestShot.withUserEdit(
            createTestShotContent(
              points: testTrajectoryPoints.sublist(0, 2),
              style: trajectoryPresets[5].style,
            ),
            now,
          ),
        );
        final Shot updated = index.shots.single;

        expect(updated.id, created.id);
        expect(updated.content.points, hasLength(2));
        expect(updated.content.style, trajectoryPresets[5].style);
        expect(updated.isFavorite, isTrue);
        expect(updated.createdAt, created.createdAt);
        expect(updated.updatedAt, now);
        expect(updated.videoRelativePath, created.videoRelativePath);
        expect(
          (await createRepository().loadIndex()).shots.single.updatedAt,
          now,
        );
      },
      '카메라가 따라간 샷: 끝 프레임 사진으로 교체하고 옛 사진 삭제, 다시 열어도 그대로 (#598)': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final Shot created = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single;
        expect(thumbnailExtractor.requestedFrameTimes, <Duration>[
          const Duration(milliseconds: 100),
        ]);

        final Shot updated = (await repository.updateShot(
          created.id,
          (Shot latestShot, DateTime now) => latestShot.withUserEdit(
            ShotContent(
              flights: <BallFlight>[
                BallFlight(
                  points: testTrajectoryPoints,
                  cameraMotion: createShiftTrack(),
                ),
              ],
              style: latestShot.content.style,
            ),
            now,
          ),
        )).shots.single;

        expect(updated.thumbnailFrameTime, const Duration(seconds: 1));
        expect(updated.thumbnailRelativePath, 'shots/${created.id}_f1000.jpg');
        expect(await resolveFile(updated.thumbnailRelativePath!).exists(), isTrue);
        expect(await resolveFile(created.thumbnailRelativePath!).exists(), isFalse);
        // 다시 열어도 같은 사진 (재추출 없음)
        thumbnailExtractor.requestedFrameTimes.clear();
        final Shot reloaded = (await createRepository().loadIndex()).shots.single;
        expect(reloaded.thumbnailFrameTime, const Duration(seconds: 1));
        expect(thumbnailExtractor.requestedFrameTimes, isEmpty);
      },
      'HDR 영상은 SDR 사본을 저장하고, HDR 가 아니면 원본을 그대로 복사, 예전 HDR 샷은 열 때 교체하며 원본 보존 (#603)': () async {
        await resetFixture();
        for (final bool isHdr in <bool>[true, false]) {
          final Shot shot = (await FileShotRepository(
            resolveDocumentsDirectory: () async => documentsDirectory,
            thumbnailExtractor: thumbnailExtractor,
            videoColorConverter: _FakeVideoColorConverter(isHdr: isHdr),
            readNow: () => now = now.add(const Duration(seconds: 1)),
          ).createShot(
            sourceVideoPath: sourceVideo.path,
            videoAspectRatio: 0.5625,
            content: createTestShotContent(),
          )).shots.last;
          expect(
            await resolveFile(shot.videoRelativePath).readAsBytes(),
            isHdr ? <int>[5, 5] : <int>[9, 8, 7, 6],
          );
        }
        // 예전에 HDR 원본으로 저장된 샷: 열 때 SDR 로 교체하고 원본은 .hdr_original 로 보존
        final FileShotRepository lazyRepository = FileShotRepository(
          resolveDocumentsDirectory: () async => documentsDirectory,
          thumbnailExtractor: thumbnailExtractor,
          videoColorConverter: _FakeVideoColorConverter(isHdr: true),
          readNow: () => now = now.add(const Duration(seconds: 1)),
        );
        final Shot oldShot = (await lazyRepository.loadIndex()).shots.last;
        await lazyRepository.convertStoredVideoToSdrIfHdr(oldShot.id);
        expect(
          await resolveFile(oldShot.videoRelativePath).readAsBytes(),
          <int>[5, 5],
        );
        expect(
          await resolveFile(
            '${oldShot.videoRelativePath}.hdr_original',
          ).readAsBytes(),
          <int>[9, 8, 7, 6],
        );
        // 변환 중 임시 파일(.part) 남지 않음
        final List<FileSystemEntity> leftovers = Directory(
          '${documentsDirectory.path}/shots',
        ).listSync().where((FileSystemEntity e) => e.path.endsWith('.part')).toList();
        expect(leftovers, isEmpty);
      },
      '즐겨찾기 켜고 끄기': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final String shotId = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single.id;

        expect(
          (await repository.setFavorite(
            shotId,
            isFavorite: true,
          )).shots.single.isFavorite,
          isTrue,
        );
        expect(
          (await createRepository().loadIndex()).shots.single.isFavorite,
          isTrue,
        );
        expect(
          (await repository.setFavorite(
            shotId,
            isFavorite: false,
          )).shots.single.isFavorite,
          isFalse,
        );
      },
      '여러 개 삭제: 최근 삭제로 옮기고 파일은 남김 > 되살리기 > 완전 삭제 때만 파일 삭제': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final List<Shot> shots = <Shot>[];
        for (var count = 0; count < 3; count++) {
          now = DateTime(2026, 12, 2, 10, count);
          shots.add(
            (await repository.createShot(
              sourceVideoPath: sourceVideo.path,
              videoAspectRatio: 0.5625,
              content: createTestShotContent(),
            )).shots.last,
          );
        }

        final ShotLibraryIndex index = await repository.deleteShots(<String>{
          shots[0].id,
          shots[2].id,
        });

        expect(index.shots.single.id, shots[1].id);
        // 다시 켜도 파일과 최근 삭제 목록이 남고, 되살리면 만든 순서 자리
        final FileShotRepository reopened = createRepository();
        expect((await reopened.loadIndex()).trashedShots, hasLength(2));
        for (final Shot deletedShot in <Shot>[shots[0], shots[2]]) {
          expect(
            await resolveFile(deletedShot.videoRelativePath).exists(),
            isTrue,
          );
        }
        final ShotLibraryIndex restored = await reopened.restoreShots(<String>{
          shots[0].id,
        });
        expect(restored.shots.map((Shot shot) => shot.id), <String>[
          shots[0].id,
          shots[1].id,
        ]);
        // 보관함에 있는 샷은 완전 삭제 대상이 아님
        await reopened.purgeShots(<String>{shots[0].id, shots[2].id});
        expect(await resolveFile(shots[0].videoRelativePath).exists(), isTrue);
        await reopened.deleteShots(<String>{shots[0].id});
        await reopened.purgeShots(<String>{shots[0].id});
        for (final Shot deletedShot in <Shot>[shots[0], shots[2]]) {
          expect(
            await resolveFile(deletedShot.videoRelativePath).exists(),
            isFalse,
          );
          expect(
            await resolveFile(deletedShot.thumbnailRelativePath!).exists(),
            isFalse,
          );
        }
        expect(await resolveFile(shots[1].videoRelativePath).exists(), isTrue);
        expect(
          (await createRepository().loadIndex()).shots.single.id,
          shots[1].id,
        );
      },
      '최근 삭제 30일: 만료를 처음 본 날은 남기고 다음 날 실행에서 삭제': () async {
        await resetFixture();
        now = DateTime(2026, 12, 2, 10);
        final FileShotRepository repository = createRepository();
        final Shot shot = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single;
        await repository.deleteShots(<String>{shot.id});

        // 30일 전 > 만료 첫 확인(같은 날 두 번) > 시계가 돌아오면 표시 지움
        for (final (DateTime openedAt, bool isMarked) in <(DateTime, bool)>[
          (DateTime(2027, 1, 1, 9), false),
          (DateTime(2027, 1, 1, 11), true),
          (DateTime(2027, 1, 1, 23), true),
          (DateTime(2026, 12, 3), false),
          (DateTime(2027, 1, 5), true),
        ]) {
          now = openedAt;
          final ShotLibraryIndex index = await createRepository().loadIndex();
          expect(index.trashedShots.single.expiredSeenAt != null, isMarked);
          expect(await resolveFile(shot.videoRelativePath).exists(), isTrue);
        }

        now = DateTime(2027, 1, 6);
        expect((await createRepository().loadIndex()).trashedShots, isEmpty);
        expect(await resolveFile(shot.videoRelativePath).exists(), isFalse);
      },
      '완전 삭제: 읽지 못한 항목에 id 가 남은 샷의 파일은 남김 (#968)': () async {
        await resetFixture();
        final Shot shot = (await createRepository().createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single;
        final File indexFile = resolveFile(
          '${FileShotRepository.shotsDirectoryName}/${FileShotRepository.indexFileName}',
        );
        final Map<String, Object?> indexJson =
            jsonDecode(await indexFile.readAsString()) as Map<String, Object?>;
        (indexJson['shots']! as List<Object?>).add(<String, Object?>{
          'broken': shot.videoRelativePath,
        });
        await indexFile.writeAsString(jsonEncode(indexJson));

        final FileShotRepository repository = createRepository();
        await repository.deleteShots(<String>{shot.id});
        // 저장 공간이 없어 먼저 비우는 길에서도 남김
        final File backupFile = resolveFile(
          '${FileShotRepository.shotsDirectoryName}/${FileShotRepository.indexFileName}.bak',
        );
        await IOOverrides.runZoned(
          () => repository.purgeShots(<String>{shot.id}),
          createFile: (String path) =>
              path.endsWith('index.json.tmp') &&
                  Zone.root.run(backupFile.existsSync)
              ? _FullDiskFile(path)
              : Zone.root.run(() => File(path)),
        );

        expect((await repository.loadIndex()).trashedShots, isEmpty);
        expect(await resolveFile(shot.videoRelativePath).exists(), isTrue);
        expect(
          await resolveFile(shot.thumbnailRelativePath!).exists(),
          isTrue,
        );
      },
      '지운 시각이 만든 시각보다 앞서면 지금부터 30일 (#969)': () async {
        await resetFixture();
        now = DateTime(2027, 3, 1);
        final FileShotRepository repository = createRepository();
        final Shot shot = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single;
        now = DateTime(2026, 12, 2);
        await repository.deleteShots(<String>{shot.id});

        // 시계가 뒤처진 채 > 바로잡힘 > 30일 안: 영상 유지, 지운 시각은 바로잡은 때
        for (final DateTime openedAt in <DateTime>[
          DateTime(2027, 1, 5),
          DateTime(2027, 1, 7),
          DateTime(2027, 3, 2),
          DateTime(2027, 3, 3),
        ]) {
          now = openedAt;
          await createRepository().loadIndex();
          expect(await resolveFile(shot.videoRelativePath).exists(), isTrue);
        }
        expect(
          (await createRepository().loadIndex()).trashedShots.single.deletedAt,
          DateTime(2027, 3, 2),
        );
      },
      '만든 시각이 미래인 샷은 만료를 3번 본 뒤 삭제, 그전에 시계를 고쳐도 30일은 남김 (#977)': () async {
        // 앱을 열 때마다의 시계: 늘 맞는 경우, 늦은 시계에서 지우고 곧 고쳐진 경우
        for (final List<DateTime> openedDays in <List<DateTime>>[
          <DateTime>[
            DateTime(2026, 12, 3),
            DateTime(2027, 1, 2),
            DateTime(2027, 2, 2),
            DateTime(2027, 3, 5),
          ],
          <DateTime>[
            DateTime(2026, 8, 24),
            DateTime(2026, 12, 4),
            DateTime(2026, 12, 5),
            DateTime(2027, 1, 4),
            DateTime(2027, 2, 4),
          ],
        ]) {
          await resetFixture();
          now = DateTime(2028, 1, 1);
          final FileShotRepository repository = createRepository();
          final Shot shot = (await repository.createShot(
            sourceVideoPath: sourceVideo.path,
            videoAspectRatio: 0.5625,
            content: createTestShotContent(),
          )).shots.single;
          now = openedDays.first;
          await repository.deleteShots(<String>{shot.id});
          for (final DateTime openedAt in openedDays) {
            now = openedAt;
            await createRepository().loadIndex();
            expect(
              await resolveFile(shot.videoRelativePath).exists(),
              isTrue,
              reason: '$openedAt',
            );
          }
          // 마지막 만료를 본 다음 날
          now = openedDays.last.add(const Duration(days: 1));
          await createRepository().loadIndex();
          expect(await resolveFile(shot.videoRelativePath).exists(), isFalse);
        }
      },
      '미리보기 추출이 실패해도 샷은 저장되고 미리보기만 없음': () async {
        await resetFixture();
        for (final _ExtractBehavior behavior in <_ExtractBehavior>[
          _ExtractBehavior.returnsFalse,
          _ExtractBehavior.throwsError,
        ]) {
          thumbnailExtractor.behavior = behavior;
          final ShotLibraryIndex index = await createRepository().createShot(
            sourceVideoPath: sourceVideo.path,
            videoAspectRatio: 0.5625,
            content: createTestShotContent(),
          );
          expect(
            index.shots.last.thumbnailRelativePath,
            isNull,
            reason: '$behavior',
          );
        }
      },
      '임시 파일 정리는 임시 폴더 안만 지우고 링크가 가리키는 곳은 그대로': () async {
        final Directory cacheDirectory = Directory(
          '${documentsDirectory.parent.path}/cache',
        );
        await File(
          '${cacheDirectory.path}/picked/copy.mp4',
        ).create(recursive: true);
        final File keptFile = await File(
          '${documentsDirectory.path}/keep.mp4',
        ).writeAsBytes(<int>[1]);
        await Link(
          '${cacheDirectory.path}/outside',
        ).create(documentsDirectory.path);

        await FileAppStorageScanner(
          resolveDirectories: () async => <Directory>[cacheDirectory],
        ).clearTemporaryFiles();

        expect(cacheDirectory.listSync(), isEmpty);
        expect(keptFile.existsSync(), isTrue);
      },
      '켤 때 정리: 전에 남은 저장용 폴더만 지움, 지금 저장 중·이름이 다른 것·원본은 그대로 (#935)': () async {
        await resetFixture();
        final Directory temporary = await Directory(
          '${sourceVideo.parent.path}/temp',
        ).create();
        final DateTime launchedAt = DateTime(2026, 12, 25, 9);
        final int launched = launchedAt.microsecondsSinceEpoch;
        Future<Directory> createFolder(String name) async {
          final Directory folder = await Directory(
            '${temporary.path}/$name/frames',
          ).create(recursive: true);
          await File('${folder.path}/frame_0.png').writeAsBytes(<int>[1]);
          return folder.parent;
        }

        final Directory leftover = await createFolder(
          'video_export_${launched - 1}',
        );
        final List<FileSystemEntity> kept = <FileSystemEntity>[
          await createFolder('video_export_${launched + 1}'),
          await createFolder('video_export_backup'),
          await createFolder('my_video_export_1'),
          await File('${temporary.path}/video_export_1').writeAsBytes(<int>[1]),
          await Link(
            '${temporary.path}/video_export_2',
          ).create(sourceVideo.parent.path),
          sourceVideo,
        ];

        await TemporaryVideoCopies(
          resolveDirectories: () async => <Directory>[temporary],
        ).deleteLeftovers(now: launchedAt);

        expect(leftover.existsSync(), isFalse);
        for (final FileSystemEntity entity in kept) {
          expect(
            FileSystemEntity.typeSync(entity.path, followLinks: false),
            isNot(FileSystemEntityType.notFound),
            reason: entity.path,
          );
        }
      },
      '저장 공간이 없어도 비우기, 그래도 못 쓰면 영상 유지 (#970)': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        for (int count = 0; count < 2; count++) {
          await repository.createShot(
            sourceVideoPath: sourceVideo.path,
            videoAspectRatio: 0.5625,
            content: createTestShotContent(),
          );
        }
        final List<Shot> shots = (await repository.loadIndex()).shots;
        final File backupFile = File(
          '${documentsDirectory.path}/shots/index.json.bak',
        );
        Future<void> purgeOnFullDisk(Shot shot, bool Function() isFull) async {
          await repository.deleteShots(<String>{shot.id});
          await IOOverrides.runZoned(
            () => repository.purgeShots(<String>{shot.id}),
            createFile: (String path) =>
                path.endsWith('index.json.tmp') && isFull()
                ? _FullDiskFile(path)
                : Zone.root.run(() => File(path)),
          );
        }

        // 직전 정상본을 비우면 써지는 경우
        await purgeOnFullDisk(
          shots[0],
          () => Zone.root.run(backupFile.existsSync),
        );
        expect(await resolveFile(shots[0].videoRelativePath).exists(), isFalse);
        // 비워도 못 쓰는 경우: 영상과 최근 삭제 항목 그대로
        await expectLater(
          purgeOnFullDisk(shots[1], () => true),
          throwsA(isA<FileSystemException>()),
        );
        expect(await resolveFile(shots[1].videoRelativePath).exists(), isTrue);
        // HDR 교체가 끊겨 보존 원본만 남은 샷: 원본은 먼저 지우지 않음
        final File originalFile = await resolveFile(
          shots[1].videoRelativePath,
        ).rename(
          resolveFile(
            '${shots[1].videoRelativePath}${Shot.hdrOriginalSuffix}',
          ).path,
        );
        await expectLater(
          purgeOnFullDisk(shots[1], () => true),
          throwsA(isA<FileSystemException>()),
        );
        expect(await originalFile.exists(), isTrue);
        expect(
          (await createRepository().loadIndex()).trashedShots.single.shot.id,
          shots[1].id,
        );
      },
      '확장자가 없거나 이상하면 mp4로 저장': () async {
        await resetFixture();
        final File oddSourceVideo = File(
          '${sourceVideo.parent.path}/clip.we!rd',
        );
        await oddSourceVideo.writeAsBytes(<int>[1]);
        final ShotLibraryIndex index = await createRepository().createShot(
          sourceVideoPath: oddSourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        );
        expect(index.shots.single.videoRelativePath, endsWith('.mp4'));
      },
    },
  );
}
