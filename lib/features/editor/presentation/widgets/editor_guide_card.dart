import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/editor/application/editor_flight_loop_preview.dart';
import 'package:ballpen_shot/features/editor/application/editor_guide_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 처음 안내 한 줄 (영상 아래, 영상을 덮지 않음): 공 캐릭터 > 할 일 한 가지 > 건너뛰기
/// 타구가 있을 때만 (구간 반복 탭이 열린 동안은 재생 단계를 세지 않음), 그 행동을 하면 다음 단계, 영상 아래쪽에 겹침 (#414)
class EditorGuideCard extends ConsumerStatefulWidget {
  const EditorGuideCard({super.key, required this.playback});

  final EditorPlayback playback;

  static String toMessage(AppLocalizations texts, EditorGuideStep step) =>
      switch (step) {
        EditorGuideStep.play => texts.editorGuidePlay,
        EditorGuideStep.selectLine => texts.editorGuideSelectLine,
        EditorGuideStep.save => texts.editorGuideSave,
      };

  @override
  ConsumerState<EditorGuideCard> createState() => _EditorGuideCardState();
}

class _EditorGuideCardState extends ConsumerState<EditorGuideCard> {
  @override
  void initState() {
    super.initState();
    widget.playback.isPlaying.addListener(_onPlayingChanged);
  }

  @override
  void dispose() {
    widget.playback.isPlaying.removeListener(_onPlayingChanged);
    super.dispose();
  }

  /// 안내가 보이는 중의 재생만 인정 (시트의 구간 반복 재생 제외)
  void _onPlayingChanged() {
    if (!widget.playback.isPlaying.value || !_canShow()) return;
    ref.read(editorGuideProvider.notifier).completeStep(EditorGuideStep.play);
  }

  bool _canShow() {
    final EditorState editorState = ref.read(editorProvider);
    return editorState.hasAnyPoint &&
        !EditorFlightLoopPreview.isLoopTabOpen(editorState);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      editorProvider.select(
        (EditorState state) => state.selectedFlightIndex != null,
      ),
      (_, bool hasSelectedFlight) {
        if (!hasSelectedFlight || !_canShow()) return;
        ref
            .read(editorGuideProvider.notifier)
            .completeStep(EditorGuideStep.selectLine);
      },
    );
    final EditorGuideStep? step = ref.watch(editorGuideProvider);
    final bool canShow = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            state.hasAnyPoint && !EditorFlightLoopPreview.isLoopTabOpen(state),
      ),
    );
    return BsAnimatedSize(
      alignment: Alignment.bottomCenter,
      child: step == null || !canShow
          ? const SizedBox(width: double.infinity)
          : _buildRow(step),
    );
  }

  /// 영상과 구분되는 검정 반투명 판 (#961), 큰 글자에서는 건너뛰기를 아래 줄로
  Widget _buildRow(EditorGuideStep step) {
    final bool isSkipBelow = BsTypography.isLargeText(context);
    final Widget skipButton = BsPillButton(
      label: AppLocalizations.of(context).introSkip,
      isTextOnly: true,
      isCompact: true,
      onPressed: ref.read(editorGuideProvider.notifier).finish,
    );
    final Widget guideRow = Row(
      children: <Widget>[
        BsIllustration(
          kind: step == EditorGuideStep.save
              ? BsIllustrationKind.taskSucceeded
              : BsIllustrationKind.analysisSearching,
          size: BsSizes.guideIllustration,
        ),
        const SizedBox(width: BsSpacing.sm),
        Expanded(child: _buildMessage(step)),
        if (!isSkipBelow) skipButton,
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.xs,
      ),
      child: BsPanel(
        style: BsSurfaceStyle.videoOverlay,
        padding: const EdgeInsets.symmetric(
          horizontal: BsSpacing.md,
          vertical: BsSpacing.xs,
        ),
        child: isSkipBelow
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[guideRow, skipButton],
              )
            : guideRow,
      ),
    );
  }

  Widget _buildMessage(EditorGuideStep step) => Semantics(
    liveRegion: true,
    child: Text(
      // 좁은 폭에서 "보세 / 요"처럼 단어 중간에서 끊지 않음
      KoreanLineBreak.keepWordsWhole(
        EditorGuideCard.toMessage(AppLocalizations.of(context), step),
      ),
      style: BsTypography.label,
    ),
  );
}
