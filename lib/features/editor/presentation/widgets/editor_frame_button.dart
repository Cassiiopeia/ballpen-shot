import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/shot_frame.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 저장 화면 비율 버튼 (소리 버튼 옆): 누를 때마다 원본 > 9:16 > 1:1 > 4:5 (영상과 같은 비율은 건너뜀)
class EditorFrameButton extends ConsumerWidget {
  const EditorFrameButton({super.key, required this.videoAspectRatio});

  final double videoAspectRatio;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShotAspectRatio aspectRatio = ref.watch(
      editorProvider.select((EditorState state) => state.clipEdit.aspectRatio),
    );
    // 공개 전에는 숨김, 이미 비율을 바꾼 샷은 되돌릴 수 있게 보임
    if (!FeatureAccess.isClipEditReleased &&
        aspectRatio == ShotAspectRatio.original) {
      return const SizedBox.shrink();
    }
    final AppLocalizations texts = AppLocalizations.of(context);
    return BsPillButton(
      label: switch (aspectRatio) {
        ShotAspectRatio.original => texts.editorFrameOriginal,
        ShotAspectRatio.portrait9x16 => '9:16',
        ShotAspectRatio.square => '1:1',
        ShotAspectRatio.portrait4x5 => '4:5',
      },
      icon: Icons.crop_rounded,
      isCompact: true,
      isLabelAnimated: true,
      onPressed: () {
        if (!ref.read(featureAccessProvider).canChangeAspectRatio) {
          unawaited(showProOfferSheet(context, ref));
          return;
        }
        ref
            .read(editorProvider.notifier)
            .setAspectRatio(_nextRatio(aspectRatio));
      },
    );
  }

  ShotAspectRatio _nextRatio(ShotAspectRatio current) {
    const List<ShotAspectRatio> ratios = ShotAspectRatio.values;
    for (int step = 1; step < ratios.length; step++) {
      final ShotAspectRatio next =
          ratios[(current.index + step) % ratios.length];
      final bool isSameAsVideo =
          next != ShotAspectRatio.original &&
          ShotFrame.of(
                flights: const [],
                aspectRatio: next,
                chosenCenter: null,
                videoAspectRatio: videoAspectRatio,
                isMirrored: false,
              ).area ==
              ShotFrame.fullArea;
      if (!isSameAsVideo) return next;
    }
    return ShotAspectRatio.original;
  }
}
