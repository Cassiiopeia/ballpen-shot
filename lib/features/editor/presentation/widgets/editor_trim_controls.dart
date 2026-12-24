import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/editor/application/film_thumbnails.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scissor_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_trim_strip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 가위 버튼: 타구가 있으면 한 번에 자동 자르기(다시 누르면 전체), 없으면 자르기 판
/// 자동이면 노란 바탕, 직접 고른 구간이면 노란 표시 (자를 수 없는 짧은 영상이면 숨김)
class EditorTrimToggleButton extends ConsumerWidget {
  const EditorTrimToggleButton({super.key, required this.playback});

  final EditorPlayback playback;

  static const String trimLabel = '자르기';
  static const String autoLabel = '자동';
  static const String manualLabel = '직접';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (bool isTrimmed, bool isAuto) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.trim != null, state.isTrimAuto),
      ),
    );
    ref.listen<ShotTrimRange?>(
      editorProvider.select(
        (EditorState state) =>
            EditorTrimEditing.selectedSuggestion(state, playback.videoDuration),
      ),
      (_, ShotTrimRange? suggestion) =>
          EditorTrimEditing.followSelectedFlight(ref, suggestion),
    );
    if (!ShotTrimRange.canTrim(playback.videoDuration)) {
      return const SizedBox.square(dimension: BsSizes.iconButton);
    }
    return BsScissorButton(
      semanticLabel: trimLabel,
      stateLabel: !isTrimmed
          ? null
          : isAuto
          ? autoLabel
          : manualLabel,
      isFilled: isAuto,
      onPressed: () {
        if (playback.isPlaying.value) playback.togglePlayback();
        if (EditorTrimEditing.toggleAuto(
          ref,
          videoDuration: playback.videoDuration,
        )) {
          BsHaptics.light();
          return;
        }
        ref.read(editorTrimModeProvider.notifier).begin();
      },
    );
  }
}

/// 자르기 편집 판 (아래 판 자리): 남는 구간 시각 > 전체 영상 필름 > 취소 · 원래대로 · 완료
/// 원본 영상은 그대로라 다시 들어와 구간을 넓히거나 원래대로 되돌림
class EditorTrimPanel extends ConsumerWidget {
  const EditorTrimPanel({super.key, required this.playback});

  final EditorPlayback playback;

  static const String restoreLabel = '원래대로';
  static const String doneLabel = '완료';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShotTrimRange? trim = ref.watch(
      editorProvider.select((EditorState state) => state.trim),
    );
    final Duration videoDuration = playback.videoDuration;
    final Duration start = trim?.start ?? Duration.zero;
    final Duration end = trim?.end ?? videoDuration;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '${PlaybackTimeFormatter.format(start)} ~ '
            '${PlaybackTimeFormatter.format(end)}',
            style: BsTypography.label.copyWith(color: BsColors.filmRange),
          ),
          const SizedBox(height: BsSpacing.sm),
          _buildStrip(ref, (
            playback.toProgress(start),
            playback.toProgress(end),
          )),
          const SizedBox(height: BsSpacing.sm),
          _buildActions(ref, isTrimmed: trim != null),
        ],
      ),
    );
  }

  Widget _buildStrip(WidgetRef ref, (double, double) range) {
    final String? videoPath = ref.watch(
      editorSessionProvider.select(
        (EditorSession session) => session.analysisVideoPath,
      ),
    );
    final thumbnails = videoPath == null
        ? null
        : ref
              .watch(
                filmThumbnailsProvider((
                  videoPath: videoPath,
                  videoDuration: playback.videoDuration,
                )),
              )
              .value;
    return ValueListenableBuilder<Duration>(
      valueListenable: playback.position,
      builder: (BuildContext context, Duration position, _) => BsTrimStrip(
        semanticLabel: EditorTrimToggleButton.trimLabel,
        progress: playback.toProgress(position),
        range: range,
        thumbnails: thumbnails ?? const [],
        onSeek: playback.seekToProgress,
        onRangeDragged: (bool isStart, double progress) {
          final Duration time = playback.videoDuration * progress;
          EditorTrimEditing.dragEdge(
            ref,
            isStart: isStart,
            time: time,
            videoDuration: playback.videoDuration,
          );
          // 옮기는 끝의 장면
          playback.seekTo(time);
        },
        onRangeDragEnd: () {},
      ),
    );
  }

  Widget _buildActions(WidgetRef ref, {required bool isTrimmed}) {
    final EditorTrimModeNotifier notifier = ref.read(
      editorTrimModeProvider.notifier,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        BsPillButton(
          label: BsLabels.cancel,
          isCompact: true,
          onPressed: notifier.cancel,
        ),
        BsPillButton(
          label: restoreLabel,
          isCompact: true,
          isTextOnly: true,
          onPressed: isTrimmed ? () => EditorTrimEditing.clear(ref) : null,
        ),
        BsPillButton(
          label: doneLabel,
          isCompact: true,
          isPrimary: true,
          onPressed: () {
            notifier.end();
            EditorTrimEditing.warnIfFlightsCut(ref);
          },
        ),
      ],
    );
  }
}
