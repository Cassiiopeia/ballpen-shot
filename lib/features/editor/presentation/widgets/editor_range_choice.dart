import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_transport_controls.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trim_controls.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 분석 전 구간 고르기 (편집 화면의 가위 판 재사용): 닫기 > 영상 > 재생 조작 > 필름 > 예상 시간 > 이 구간 분석하기
class EditorRangeChoice extends ConsumerWidget {
  const EditorRangeChoice({
    super.key,
    required this.playback,
    required this.video,
    required this.videoAspectRatio,
    this.describeRangeEstimate,
  });

  /// 분석할 수 있는 최소 구간 (타격음 앞뒤를 보는 길이)
  static const Duration minimumRangeDuration = Duration(seconds: 5);

  final EditorPlayback playback;
  final Widget video;
  final double videoAspectRatio;
  final String? Function(Duration rangeDuration)? describeRangeEstimate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final (Duration start, Duration end) = ref.watch(
      editorProvider.select(
        (EditorState state) => (
          state.trim?.start ?? Duration.zero,
          state.trim?.end ?? playback.videoDuration,
        ),
      ),
    );
    final bool isLongEnough = end - start >= minimumRangeDuration;
    final String? line = isLongEnough
        ? describeRangeEstimate?.call(end - start)
        : texts.analysisRangeTooShort(minimumRangeDuration.inSeconds);
    return SafeArea(
      child: Column(
        children: <Widget>[
          // 편집 화면 위 줄과 같은 닫기 자리
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BsSpacing.screenEdge,
              vertical: BsSpacing.xs,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: BsIconButton(
                icon: Icons.close_rounded,
                semanticLabel: texts.commonClose,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: AspectRatio(aspectRatio: videoAspectRatio, child: video),
            ),
          ),
          // 스윙 위치를 보며 찾는 재생·프레임 이동
          EditorTransportControls(playback: playback),
          EditorTrimPanel(
            playback: playback,
            footer: Column(
              children: <Widget>[
                if (line != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: BsSpacing.sm),
                    child: Text(
                      line,
                      textAlign: TextAlign.center,
                      style: BsTypography.body.copyWith(
                        color: BsColors.textSecondary,
                      ),
                    ),
                  ),
                BsPillButton(
                  label: texts.analysisRangeStart,
                  isExpanded: true,
                  isPrimary: true,
                  onPressed: isLongEnough
                      ? () => Navigator.of(
                          context,
                        ).pop(AnalysisRange(start: start, end: end))
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
