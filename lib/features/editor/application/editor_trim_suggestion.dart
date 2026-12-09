import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/active_editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_trim_editing.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/core/format/playback_time_formatter.dart';

/// 편집을 여는 동안 한 번, 타구가 정해지면(분석이 끝났거나 저장된 타구가 있을 때) 타구 앞뒤만 남기자고 제안
/// 제안 구간: 첫 타구 임팩트 2초 전 ~ 마지막 타구 착지 2초 뒤 > 알림의 [적용] 한 번으로 반영 (자동 적용 안 함)
/// 이미 자른 샷, 자르기 편집 중, 줄어드는 길이가 1초 미만이면 제안하지 않음
final editorTrimSuggestionProvider = Provider.autoDispose<void>((Ref ref) {
  bool hasOffered = false;

  void offerIfReady() {
    if (hasOffered) return;
    final EditorState editorState = ref.read(editorProvider);
    final EditorPlayback? playback = ref
        .read(activeEditorPlaybackProvider)
        .current;
    final bool isAnalyzing =
        ref.read(autoTrackProvider).status == AutoTrackStatus.analyzing;
    if (playback == null ||
        isAnalyzing ||
        editorState.trim != null ||
        ref.read(editorTrimModeProvider).isEditing ||
        !editorState.hasAnyPoint) {
      return;
    }
    final ShotTrimRange? suggestion = ShotTrimRange.suggestedFor(
      editorState.flights,
      videoDuration: playback.videoDuration,
    );
    hasOffered = true;
    if (suggestion == null) return;
    ref
        .read(editorNoticeProvider.notifier)
        .showSuggestion(
          message:
              '타구 앞뒤만 남길까요? ${PlaybackTimeFormatter.formatWholeSeconds(suggestion.start)}'
              ' ~ ${PlaybackTimeFormatter.formatWholeSeconds(suggestion.end)}',
          actionLabel: '적용',
          onAction: () => ref.read(editorProvider.notifier).setTrim(suggestion),
        );
  }

  ref.listen(
    editorProvider.select((EditorState state) => state.flights),
    (_, _) => offerIfReady(),
  );
  ref.listen(
    autoTrackProvider.select((AutoTrackState state) => state.status),
    (_, _) => offerIfReady(),
  );
  // 저장된 타구가 있는 샷은 열자마자
  Future<void>.microtask(offerIfReady);
});
