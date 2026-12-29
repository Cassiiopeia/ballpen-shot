import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/output_timeline.dart';
import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_step_badge.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 필름 위 "치는 순간 느리게" 배지: 누를 때마다 끔 > 0.5× > 0.25×, 느린 구간 위에 놓임
/// 타구(치는 순간)가 있을 때만
class EditorSlowMotionBadge extends ConsumerWidget {
  const EditorSlowMotionBadge({super.key, required this.videoDuration});

  final Duration videoDuration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      ShotSlowMotion slowMotion,
      List<BallFlight> flights,
      ShotTrimRange? trim,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.clipEdit.slowMotion, state.flights, state.trim),
      ),
    );
    // 공개 전에는 숨김, 이미 건 샷은 되돌릴 수 있게 보임
    final bool isShown =
        FeatureAccess.isSlowMotionSupported &&
        (FeatureAccess.isClipEditReleased ||
            slowMotion != ShotSlowMotion.off) &&
        videoDuration > Duration.zero &&
        OutputTimeline.slowWindowsOf(flights).isNotEmpty;
    if (!isShown) return const SizedBox.shrink();
    final AppLocalizations texts = AppLocalizations.of(context);
    // 저장 길이: 자른 구간 + 느린 구간 (저장 배속은 저장 화면에서)
    final OutputTimeline timeline = OutputTimeline.of(
      videoDuration: videoDuration,
      trim: trim,
      slowFactor: slowMotion.factor,
      flights: flights,
    );
    final (Duration start, Duration end) = OutputTimeline.slowWindowsOf(
      flights,
    ).first;
    // 첫 느린 구간 가운데의 필름 위 자리 (-1..1)
    final OutputTimeline wholeVideo = OutputTimeline.of(
      videoDuration: videoDuration,
      slowFactor: slowMotion.factor,
      flights: flights,
    );
    final double center =
        (wholeVideo.toOutput(start) + wholeVideo.toOutput(end)).inMicroseconds /
        2 /
        wholeVideo.outputDuration.inMicroseconds;
    return Align(
      alignment: Alignment((center * 2 - 1).clamp(-1, 1), 0),
      child: BsStepBadge(
        label: slowMotion == ShotSlowMotion.off
            ? texts.editorSlowMotionOff
            : texts.editorSlowMotionOn(
                slowMotion == ShotSlowMotion.half ? '0.5' : '0.25',
                (timeline.outputDuration.inMilliseconds / 1000).toStringAsFixed(
                  1,
                ),
              ),
        stepCount: ShotSlowMotion.values.length,
        step: slowMotion.index,
        onPressed: () {
          if (!ref.read(featureAccessProvider).canUseSlowMotion) {
            unawaited(showProOfferSheet(context, ref));
            return;
          }
          ref
              .read(editorProvider.notifier)
              .setSlowMotion(
                ShotSlowMotion.values[(slowMotion.index + 1) %
                    ShotSlowMotion.values.length],
              );
        },
      ),
    );
  }
}
