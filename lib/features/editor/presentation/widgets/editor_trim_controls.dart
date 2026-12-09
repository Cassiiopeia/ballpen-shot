import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 위 오른쪽 자르기 버튼: 누르면 자르기 편집 시작 (편집 중이거나 자를 수 없는 짧은 영상이면 숨김)
class EditorTrimToggleButton extends ConsumerWidget {
  const EditorTrimToggleButton({super.key, required this.playback});

  final EditorPlayback playback;

  static const String trimLabel = '자르기';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isEditing = ref.watch(editorTrimModeProvider).isEditing;
    final bool isTrimmed = ref.watch(
      editorProvider.select((EditorState state) => state.trim != null),
    );
    if (isEditing || !ShotTrimRange.canTrim(playback.videoDuration)) {
      return const SizedBox.shrink();
    }
    return BsPillButton(
      label: trimLabel,
      icon: Icons.content_cut_rounded,
      isCompact: true,
      isPrimary: isTrimmed,
      onPressed: ref.read(editorTrimModeProvider.notifier).begin,
    );
  }
}

/// 자르기 편집 중 영상 아래 도구 줄: 전체(자른 것 풀기) · 여기부터 · 여기까지 · 확인
/// 필름 손잡이를 끌거나 재생 위치를 시작·끝으로 지정
class EditorTrimToolRow extends ConsumerWidget {
  const EditorTrimToolRow({super.key, required this.playback});

  final EditorPlayback playback;

  static const String clearLabel = '전체';
  static const String startHereLabel = '여기부터';
  static const String endHereLabel = '여기까지';
  static const String doneLabel = '확인';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isEditing = ref.watch(editorTrimModeProvider).isEditing;
    if (!isEditing) return const SizedBox.shrink();
    final bool isTrimmed = ref.watch(
      editorProvider.select((EditorState state) => state.trim != null),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: BsSpacing.sm),
      child: Wrap(
        spacing: BsSpacing.xs,
        children: <Widget>[
          if (isTrimmed)
            BsPillButton(
              label: clearLabel,
              isCompact: true,
              onPressed: () => EditorTrimEditing.clear(ref),
            ),
          BsPillButton(
            label: startHereLabel,
            isCompact: true,
            onPressed: () => _setEdgeAtPosition(ref, isStart: true),
          ),
          BsPillButton(
            label: endHereLabel,
            isCompact: true,
            onPressed: () => _setEdgeAtPosition(ref, isStart: false),
          ),
          BsPillButton(
            label: doneLabel,
            isCompact: true,
            isPrimary: true,
            onPressed: () {
              ref.read(editorTrimModeProvider.notifier).end();
              EditorTrimEditing.warnIfFlightsCut(ref);
            },
          ),
        ],
      ),
    );
  }

  void _setEdgeAtPosition(WidgetRef ref, {required bool isStart}) =>
      EditorTrimEditing.setEdgeAt(
        ref,
        isStart: isStart,
        position: playback.position.value,
        videoDuration: playback.videoDuration,
      );
}
