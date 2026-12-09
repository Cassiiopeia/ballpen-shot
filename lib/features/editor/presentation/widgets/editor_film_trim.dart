import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';

/// 필름 줄의 자르기 연결: 남기는 구간(밖은 어둡게), 편집 중이면 양 끝 손잡이 구간과 끌기 동작
/// 손잡이를 놓으면 옮긴 끝의 장면으로 이동하고 잘리는 타구를 알림
class EditorFilmTrim {
  const EditorFilmTrim._({
    required this.isEditing,
    required this.keptRange,
    required this.editingRange,
    required this.onDragStart,
    required this.onDragged,
    required this.onDragEnd,
  });

  /// 자르기 편집 중 (손잡이 표시)
  final bool isEditing;

  /// 남기는 구간 0..1 (자르지 않았으면 null)
  final (double, double)? keptRange;

  /// 손잡이 구간 0..1 (자르지 않았으면 전체)
  final (double, double) editingRange;
  final VoidCallback onDragStart;
  final void Function(bool isStart, double progress) onDragged;
  final void Function(bool isStart) onDragEnd;

  static EditorFilmTrim watch(WidgetRef ref, EditorPlayback playback) {
    final bool isEditing = ref.watch(editorTrimModeProvider).isEditing;
    final ShotTrimRange? trim = ref.watch(
      editorProvider.select((EditorState state) => state.trim),
    );
    final Duration videoDuration = playback.videoDuration;
    final (double, double) trimmedProgress = (
      playback.toProgress(trim?.start ?? Duration.zero),
      playback.toProgress(trim?.end ?? videoDuration),
    );
    return EditorFilmTrim._(
      isEditing: isEditing,
      keptRange: trim == null ? null : trimmedProgress,
      editingRange: trimmedProgress,
      onDragStart: ref.read(editorProvider.notifier).recordUndoPoint,
      onDragged: (bool isStart, double progress) => EditorTrimEditing.dragEdge(
        ref,
        isStart: isStart,
        time: videoDuration * progress,
        videoDuration: videoDuration,
      ),
      onDragEnd: (bool isStart) {
        final ShotTrimRange? movedTrim = ref.read(editorProvider).trim;
        playback.seekTo(
          isStart
              ? movedTrim?.start ?? Duration.zero
              : movedTrim?.end ?? videoDuration,
        );
        EditorTrimEditing.warnIfFlightsCut(ref);
      },
    );
  }
}
