import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/analysis_limit_gate.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_analysis_link.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/application/editor_start_prompt_provider.dart';
import 'package:ballpen_shot/presentation/design/components/bs_ball_count.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_glow.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 시작·다시 분석: 샷은 횟수 확인 > 화면 밖 분석 연결이 있으면 대기열에서, 없으면 편집기 안에서
Future<void> startEditorAnalysis(WidgetRef ref) async {
  final EditorSession session = ref.read(editorSessionProvider);
  final EditorAnalysisLink? analysisLink = session.analysisLink;
  final String? shotId = session.shotId;
  if (shotId != null && !await confirmRefind(ref.context, ref, shotId)) return;
  if (analysisLink != null) {
    analysisLink.restartAnalysis();
  } else {
    await ref.read(autoTrackProvider.notifier).restart();
  }
}

/// 분석 전 영상 아래쪽: '분석 시작' + 남은 골프공 (재생 중에는 옅게, 누를 수는 있음)
class EditorStartAnalysisPrompt extends ConsumerWidget {
  const EditorStartAnalysisPrompt({super.key, required this.playback});

  final EditorPlayback playback;

  // 재생 중 진하기
  static const double _playingOpacity = 0.35;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isShown = ref.watch(editorShouldShowStartPromptProvider);
    return AnimatedSwitcher(
      duration: BsMotion.resolve(context, BsMotion.normal),
      child: isShown
          ? ValueListenableBuilder<bool>(
              valueListenable: playback.isPlaying,
              child: _buildContent(context, ref),
              builder: (BuildContext context, bool isPlaying, Widget? child) =>
                  AnimatedOpacity(
                    opacity: isPlaying ? _playingOpacity : 1,
                    duration: BsMotion.resolve(context, BsMotion.normal),
                    child: child,
                  ),
            )
          : const SizedBox.shrink(),
    );
  }

  Widget _buildContent(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    // null: 제한 없음 (공을 보이지 않음)
    final int? remaining = ref.watch(remainingAnalysisCountProvider);
    return Padding(
      padding: const EdgeInsets.only(top: BsSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          DecoratedBox(
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(BsRadius.pill)),
              boxShadow: BsGlow.startButton,
            ),
            child: BsPillButton(
              label: texts.analysisStart,
              isPrimary: true,
              onPressed: () => unawaited(startEditorAnalysis(ref)),
            ),
          ),
          if (remaining != null) ...<Widget>[
            const SizedBox(height: BsSpacing.xs),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: BsSpacing.sm,
              children: <Widget>[
                ExcludeSemantics(
                  child: BsBallCount(
                    remaining: remaining,
                    total: FeatureAccess.freeDailyAnalysisCount,
                  ),
                ),
                Text(
                  texts.analysisLeftToday(remaining),
                  style: BsTypography.label.copyWith(
                    shadows: const <Shadow>[
                      Shadow(
                        color: BsColors.handleOutline,
                        blurRadius: BsSpacing.xs,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
