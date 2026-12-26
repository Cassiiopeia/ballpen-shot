import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/storage/atomic_file_writer.dart';
import 'package:ballpen_shot/features/library/application/file_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_judgement_file.dart';
import 'package:ballpen_shot/features/library/application/shot_index_file.dart';
import 'package:ballpen_shot/features/library/application/shot_thumbnail_extractor.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shot_test_factory.dart';
import '../../support/table_test_runner.dart';

/// 정해 둔 대로 동작하는 미리보기 추출: 파일 쓰기, 없음, 예외
enum _ExtractBehavior { writesFile, returnsFalse, throwsError }

class _FakeThumbnailExtractor implements ShotThumbnailExtractor {
  _ExtractBehavior behavior = _ExtractBehavior.writesFile;

  @override
  Future<bool> extractThumbnail({
    required String videoPath,
    required String thumbnailPath,
    required Duration frameTime,
  }) async {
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
    '색인 안전 표: 임시 파일 잔재, 쓰기 실패, 깨진 색인, 동시 저장',
    <String, FutureOr<void> Function()>{
      '쓰다 만 임시 파일이 남아 있어도 기존 색인을 읽고 임시 파일은 정리': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        );
        final File temporaryFile = File(
          '${readIndexFile().path}${AtomicFileWriter.temporaryFileSuffix}',
        );
        await temporaryFile.writeAsString('{"schemaVersion":1,"shots":[{"id"');

        final ShotLibraryIndex reloaded = await createRepository().loadIndex();
        expect(reloaded.shots, hasLength(1));
        expect(await temporaryFile.exists(), isFalse);
      },
      '색인 쓰기가 실패하면 기존 색인 유지, 복사한 영상은 정리': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final Shot keptShot = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single;
        final String indexTextBefore = await readIndexFile().readAsString();

        // 임시 파일 자리에 폴더를 두어 쓰기 실패 유도
        final Directory blockingDirectory = Directory(
          '${readIndexFile().path}${AtomicFileWriter.temporaryFileSuffix}',
        );
        await blockingDirectory.create();
        await expectLater(
          repository.createShot(
            sourceVideoPath: sourceVideo.path,
            videoAspectRatio: 0.5625,
            content: createTestShotContent(),
          ),
          throwsA(isA<FileSystemException>()),
        );

        expect(await readIndexFile().readAsString(), indexTextBefore);
        expect((await repository.loadIndex()).shots.single.id, keptShot.id);
        final List<String> videoFileNames = documentsDirectory
            .listSync(recursive: true)
            .whereType<File>()
            .map((File file) => file.path)
            .where((String path) => path.endsWith('.mov'))
            .toList();
        expect(videoFileNames, hasLength(1));

        // 막힌 것이 풀리면 이어서 저장 가능 (앞선 실패가 다음 작업을 막지 않음)
        await blockingDirectory.delete();
        expect(
          (await repository.createShot(
            sourceVideoPath: sourceVideo.path,
            videoAspectRatio: 0.5625,
            content: createTestShotContent(),
          )).shots,
          hasLength(2),
        );
      },
      '깨진 색인은 따로 보관하고 빈 보관함으로 시작, 이후 저장 가능': () async {
        await resetFixture();
        final File indexFile = readIndexFile();
        await indexFile.create(recursive: true);
        await indexFile.writeAsString('{"schemaVersion":1,"shots":[');

        final FileShotRepository repository = createRepository();
        expect((await repository.loadIndex()).shots, isEmpty);
        expect(
          await File(
            '${indexFile.path}${ShotIndexFile.corruptFileSuffix}',
          ).exists(),
          isTrue,
        );
        expect(
          (await repository.createShot(
            sourceVideoPath: sourceVideo.path,
            videoAspectRatio: 0.5625,
            content: createTestShotContent(),
          )).shots,
          hasLength(1),
        );
      },
      '동시에 요청한 저장도 하나씩 순서대로 기록': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final List<ShotLibraryIndex> indexes =
            await Future.wait(<Future<ShotLibraryIndex>>[
              for (var count = 0; count < 4; count++)
                repository.createShot(
                  sourceVideoPath: sourceVideo.path,
                  videoAspectRatio: 0.5625,
                  content: createTestShotContent(),
                ),
            ]);
        expect(indexes.last.shots, hasLength(4));
        expect(
          indexes.last.shots.map((Shot shot) => shot.id).toSet(),
          hasLength(4),
        );
        expect((await createRepository().loadIndex()).shots, hasLength(4));
      },
      '되살린 뒤 색인을 잃어도 직전 정상본의 만료 표시로 지우지 않음 (#953)': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final Shot shot = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single;
        await repository.deleteShots(<String>{shot.id});
        now = DateTime(2027, 1, 5);
        final FileShotRepository expired = createRepository();
        await expired.restoreShots(<String>{shot.id});
        await readIndexFile().delete();

        for (final DateTime openedAt in <DateTime>[
          DateTime(2027, 1, 6),
          DateTime(2027, 1, 7),
        ]) {
          now = openedAt;
          await createRepository().loadIndex();
        }
        expect(await resolveFile(shot.videoRelativePath).exists(), isTrue);
      },
      '분석 판단값 파일(#69): 색인 밖에 저장, 재시작 뒤 읽기, 깨진 파일은 없음, 완전 삭제 때 함께 삭제': () async {
        await resetFixture();
        final FileShotRepository repository = createRepository();
        final String shotId = (await repository.createShot(
          sourceVideoPath: sourceVideo.path,
          videoAspectRatio: 0.5625,
          content: createTestShotContent(),
        )).shots.single.id;
        final File judgementFile = resolveFile(
          '${FileShotRepository.shotsDirectoryName}/${ShotAnalysisJudgementFile.fileNameFor(shotId)}',
        );
        expect(await repository.loadAnalysisJudgement(shotId), isNull);

        await repository.saveAnalysisJudgement(shotId, <String, Object?>{
          'outcome': 'success',
        });
        expect(
          await createRepository().loadAnalysisJudgement(shotId),
          <String, Object?>{'outcome': 'success'},
        );
        expect(await readIndexFile().readAsString(), isNot(contains('outcome')));

        await judgementFile.writeAsString('{broken');
        expect(await createRepository().loadAnalysisJudgement(shotId), isNull);

        await repository.deleteShots(<String>{shotId});
        expect(await judgementFile.exists(), isTrue);
        await repository.purgeShots(<String>{shotId});
        expect(await judgementFile.exists(), isFalse);
      },
    },
  );
}
