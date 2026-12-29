import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 원본 소리 켜고 끄기 (영상 영역 왼쪽 아래, 선 보이기 버튼과 같은 높이): 끈 동안은 선택 상태(흰 고리)
class EditorSoundButton extends ConsumerWidget {
  const EditorSoundButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isSoundMuted = ref.watch(
      editorProvider.select((EditorState state) => state.clipEdit.isSoundMuted),
    );
    // 공개 전에는 숨김, 이미 끈 샷은 다시 켤 수 있게 보임
    if (!FeatureAccess.isClipEditReleased && !isSoundMuted) {
      return const SizedBox.shrink();
    }
    final AppLocalizations texts = AppLocalizations.of(context);
    return BsIconButton(
      icon: isSoundMuted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
      semanticLabel: isSoundMuted
          ? texts.editorTurnSoundOn
          : texts.editorTurnSoundOff,
      isSelected: isSoundMuted,
      onPressed: () {
        if (!ref.read(featureAccessProvider).canMuteSound) {
          unawaited(showProOfferSheet(context, ref));
          return;
        }
        ref.read(editorProvider.notifier).toggleSound();
      },
    );
  }
}
