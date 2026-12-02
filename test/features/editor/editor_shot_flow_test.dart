import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

const String _sourceVideoPath = '/videos/swing.mp4';
const double _videoAspectRatio = 9 / 16;

List<Override> _createMemoryLibraryOverrides({
  List<Shot> savedShots = const <Shot>[],
}) {
  return [
    shotRepositoryProvider.overrideWithValue(
      MemoryShotRepository(initialIndex: ShotLibraryIndex(shots: savedShots)),
    ),
  ];
}

void main() {
  group('완료 > 다시 열기 > 갱신 (메모리 저장소)', () {
    late ProviderContainer container;

    EditorState readEditor() => container.read(editorProvider);
    ShotLibraryState readLibrary() =>
        container.read(shotLibraryProvider).requireValue;

    /// 편집 화면의 "완료"와 같은 저장 호출
    Future<void> saveCurrentEdit() {
      final EditorSession session = container.read(editorSessionProvider);
      return container
          .read(shotLibraryProvider.notifier)
          .saveShot(
            shotId: session.shotId,
            sourceVideoPath: session.sourceVideoPath,
            videoAspectRatio: _videoAspectRatio,
            content: readEditor().currentContent,
          );
    }

    setUp(() async {
      container = ProviderContainer(overrides: _createMemoryLibraryOverrides());
      addTearDown(container.dispose);
      await container.read(shotLibraryProvider.future);
      // autoDispose 유지용 구독
      container.listen(editorProvider, (_, _) {});
    });

    test('새 영상: 변경 없음으로 시작, 점을 찍으면 저장 안 한 변경', () {
      container
          .read(editorSessionProvider.notifier)
          .open(EditorSession.newVideo(sourceVideoPath: _sourceVideoPath));
      expect(readEditor().hasUnsavedChanges, isFalse);
      expect(readEditor().selectedPresetId, trajectoryPresets.first.id);

      container
          .read(editorProvider.notifier)
          .addOrReplacePoint(Duration.zero, const Offset(0.5, 0.5));
      expect(readEditor().hasUnsavedChanges, isTrue);

      container.read(editorProvider.notifier).undo();
      expect(readEditor().hasUnsavedChanges, isFalse);
    });

    test('스타일·좌우 반전만 바꿔도 저장 안 한 변경, 탭 선택·배속은 아님', () {
      final EditorNotifier editorNotifier = container.read(
        editorProvider.notifier,
      );
      editorNotifier.selectTab(EditorTab.video);
      editorNotifier.setPlaybackSpeed(0.5);
      editorNotifier.toggleFullPath();
      expect(readEditor().hasUnsavedChanges, isFalse);

      editorNotifier.toggleMirror();
      expect(readEditor().hasUnsavedChanges, isTrue);
      editorNotifier.toggleMirror();
      editorNotifier.applyPreset(trajectoryPresets[1]);
      expect(readEditor().hasUnsavedChanges, isTrue);
    });

    test('점 0개로 완료해도 저장', () async {
      container
          .read(editorSessionProvider.notifier)
          .open(EditorSession.newVideo(sourceVideoPath: _sourceVideoPath));
      await saveCurrentEdit();
      expect(readLibrary().shots.single.content.points, isEmpty);
    });

    test('완료 > 샷 다시 열기 > 이어서 편집 > 완료하면 같은 샷 갱신', () async {
      // 새 영상 편집 후 완료
      container
          .read(editorSessionProvider.notifier)
          .open(EditorSession.newVideo(sourceVideoPath: _sourceVideoPath));
      final EditorNotifier editorNotifier = container.read(
        editorProvider.notifier,
      );
      editorNotifier.addOrReplacePoint(
        const Duration(milliseconds: 100),
        const Offset(0.2, 0.8),
      );
      editorNotifier.addOrReplacePoint(
        const Duration(milliseconds: 700),
        const Offset(0.6, 0.3),
      );
      editorNotifier.applyPreset(trajectoryPresets[2]);
      editorNotifier.toggleMirror();
      await saveCurrentEdit();

      final Shot savedShot = readLibrary().shots.single;
      expect(savedShot.content.points, hasLength(2));
      expect(savedShot.content.style, trajectoryPresets[2].style);
      expect(savedShot.content.isMirrored, isTrue);
      expect(savedShot.videoAspectRatio, _videoAspectRatio);

      // 다시 열기: 저장한 내용 그대로, 변경 없음, 되돌리기 기록 없음
      container
          .read(editorSessionProvider.notifier)
          .open(EditorSession.savedShot(savedShot));
      expect(readEditor().currentContent.points, savedShot.content.points);
      // 열면 아무 타구도 선택하지 않음
      expect(readEditor().selectedFlightIndex, isNull);
      expect(readEditor().style, trajectoryPresets[2].style);
      expect(readEditor().selectedPresetId, trajectoryPresets[2].id);
      expect(readEditor().isMirrored, isTrue);
      expect(readEditor().hasUnsavedChanges, isFalse);
      expect(readEditor().canUndo, isFalse);

      // 이어서 편집 후 완료: 새로 만들지 않고 갱신 (타구를 골라 점 추가)
      container.read(editorProvider.notifier).selectFlight(0);
      container
          .read(editorProvider.notifier)
          .addOrReplacePoint(
            const Duration(milliseconds: 1300),
            const Offset(0.9, 0.6),
          );
      expect(readEditor().hasUnsavedChanges, isTrue);
      await saveCurrentEdit();

      expect(readLibrary().shots, hasLength(1));
      expect(readLibrary().shots.single.id, savedShot.id);
      expect(readLibrary().shots.single.content.points, hasLength(3));
      expect(readLibrary().shots.single.createdAt, savedShot.createdAt);
    });

    test('기본 스타일 지정 > 새 영상은 그 스타일로 시작', () async {
      final TrajectoryStyle customStyle = trajectoryPresets[4].style.copyWith(
        thickness: 9,
      );
      await container
          .read(shotLibraryProvider.notifier)
          .saveDefaultStyle(customStyle);
      container
          .read(editorSessionProvider.notifier)
          .open(
            EditorSession.newVideo(
              sourceVideoPath: _sourceVideoPath,
              defaultStyle: readLibrary().defaultStyle,
            ),
          );
      expect(readEditor().style, customStyle);
      expect(readEditor().selectedPresetId, isNull);
      expect(readEditor().hasUnsavedChanges, isFalse);

      // 프리셋 그대로를 기본값으로 두면 그 프리셋이 선택된 채 시작
      await container
          .read(shotLibraryProvider.notifier)
          .saveDefaultStyle(trajectoryPresets[6].style);
      container
          .read(editorSessionProvider.notifier)
          .open(
            EditorSession.newVideo(defaultStyle: readLibrary().defaultStyle),
          );
      expect(readEditor().selectedPresetId, trajectoryPresets[6].id);
    });
  });
}
