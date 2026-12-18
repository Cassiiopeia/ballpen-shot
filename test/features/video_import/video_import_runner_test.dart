import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/free_disk_space_reader.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_runner.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_state.dart';

import '../../support/table_test_runner.dart';

class _FakeDiskSpaceReader implements FreeDiskSpaceReader {
  _FakeDiskSpaceReader(this.freeBytesByCall);

  // 호출 순서대로 돌려줄 남은 바이트 (끝나면 마지막 값 반복)
  final List<int?> freeBytesByCall;
  int callCount = 0;

  @override
  Future<int?> readFreeBytes() async {
    final int index = callCount < freeBytesByCall.length
        ? callCount
        : freeBytesByCall.length - 1;
    callCount++;
    return freeBytesByCall[index];
  }
}

({ProviderContainer container, AppPreferenceStore store}) _newContainer() {
  final AppPreferenceStore store = MemoryAppPreferenceStore();
  final ProviderContainer container = ProviderContainer(
    overrides: [appPreferenceStoreProvider.overrideWithValue(store)],
  );
  return (container: container, store: store);
}

/// 임시 폴더에 영상 n개 만들기 (가져오기가 지우는 임시 사본 역할)
List<String> _createTemporaryVideos(int count) {
  final Directory directory = Directory.systemTemp.createTempSync('import_');
  return <String>[
    for (int index = 0; index < count; index++)
      (File(
        '${directory.path}/video_$index.mp4',
      )..writeAsBytesSync(<int>[1])).path,
  ];
}

void main() {
  testRows(
    '가져오기: 취소·저장 공간 부족·저장 실패·앱 종료는 들어온 영상을 남기고 반쪽·임시 파일을 남기지 않음',
    <String, Function()>{
      '취소: 지금 영상까지 넣고 멈춤, 남은 영상 임시 사본 삭제, 들어온 수 안내': () async {
        final environment = _newContainer();
        final VideoImportNotifier notifier = environment.container.read(
          videoImportProvider.notifier,
        );
        final List<String> paths = _createTemporaryVideos(4);
        final List<String> imported = <String>[];
        await VideoImportRunner(
          notifier: notifier,
          diskSpaceReader: _FakeDiskSpaceReader(<int?>[null]),
          isActive: () => true,
          importOne: (String path) async {
            imported.add(path);
            if (imported.length == 2) notifier.requestCancel();
            return ImportedVideoResult.savedAsShot;
          },
        ).run(paths);
        final VideoImportState state = environment.container.read(
          videoImportProvider,
        );
        expect(imported.length, 2);
        expect(state.phase, VideoImportPhase.cancelled);
        expect(state.importedCount, 2);
        expect(paths.where((String path) => File(path).existsSync()), isEmpty);
        environment.container.dispose();
      },
      '저장 공간 부족: 부족해진 영상부터 넣지 않고 멈춤, 일반 안내 단계': () async {
        final environment = _newContainer();
        final VideoImportNotifier notifier = environment.container.read(
          videoImportProvider.notifier,
        );
        final List<String> paths = _createTemporaryVideos(4);
        int importedCount = 0;
        await VideoImportRunner(
          notifier: notifier,
          // 영상 둘까지 충분, 셋째부터 바닥 아래
          diskSpaceReader: _FakeDiskSpaceReader(<int?>[1 << 40, 1 << 40, 100]),
          isActive: () => true,
          importOne: (String path) async {
            importedCount++;
            return ImportedVideoResult.savedAsShot;
          },
        ).run(paths);
        final VideoImportState state = environment.container.read(
          videoImportProvider,
        );
        expect(importedCount, 2);
        expect(state.phase, VideoImportPhase.stoppedForLowSpace);
        expect(state.importedCount, 2);
        expect(state.notImportedCount, 2);
        expect(paths.where((String path) => File(path).existsSync()), isEmpty);
        environment.container.dispose();
      },
      '저장 실패(#499): 조용히 분석으로 넘기지 않고 거기서 멈춤, 들어온 영상은 그대로, 안내 단계': () async {
        final environment = _newContainer();
        final VideoImportNotifier notifier = environment.container.read(
          videoImportProvider.notifier,
        );
        final List<String> paths = _createTemporaryVideos(4);
        int attemptedCount = 0;
        await VideoImportRunner(
          notifier: notifier,
          diskSpaceReader: _FakeDiskSpaceReader(<int?>[null]),
          isActive: () => true,
          importOne: (String path) async {
            attemptedCount++;
            return attemptedCount == 3
                ? ImportedVideoResult.saveFailed
                : ImportedVideoResult.savedAsShot;
          },
        ).run(paths);
        final VideoImportState state = environment.container.read(
          videoImportProvider,
        );
        expect(attemptedCount, 3);
        expect(state.phase, VideoImportPhase.stoppedForSaveFailure);
        expect(state.importedCount, 2);
        expect(paths.where((String path) => File(path).existsSync()), isEmpty);
        environment.container.dispose();
      },
      '앱 종료: 끊긴 기록이 있으면 다음 실행에 빠진 수만 안내, 끝까지 했으면 아무 말 없음': () async {
        final environment = _newContainer();
        await environment.store.writeString(
          VideoImportNotifier.runningRecordPreferenceKey,
          '12,5',
        );
        await environment.container
            .read(videoImportProvider.notifier)
            .restoreInterruptedRun();
        final VideoImportState interrupted = environment.container.read(
          videoImportProvider,
        );
        expect(interrupted.phase, VideoImportPhase.interrupted);
        expect(interrupted.notImportedCount, 7);
        environment.container.dispose();

        final finishedRun = _newContainer();
        final VideoImportNotifier notifier = finishedRun.container.read(
          videoImportProvider.notifier,
        );
        await VideoImportRunner(
          notifier: notifier,
          diskSpaceReader: _FakeDiskSpaceReader(<int?>[null]),
          isActive: () => true,
          importOne: (String path) async => ImportedVideoResult.analyzedOnly,
        ).run(<String>['a.mp4', 'b.mp4']);
        // 끝까지 넣었으면 기록이 비어 다음 실행에 안내 없음
        final nextStart = ProviderContainer(
          overrides: [
            appPreferenceStoreProvider.overrideWithValue(finishedRun.store),
          ],
        );
        await nextStart
            .read(videoImportProvider.notifier)
            .restoreInterruptedRun();
        expect(
          nextStart.read(videoImportProvider).phase,
          VideoImportPhase.idle,
        );
        nextStart.dispose();
        finishedRun.container.dispose();
      },
    },
  );
}
