import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_texts.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상을 만든 뒤: 실패 안내 > 아직 안 한 전달 동작 > 닫기
/// 갤러리에 담았으면 저장 버튼 없이 공유하기가 주 버튼
class EditorExportDeliveryActions extends ConsumerWidget {
  const EditorExportDeliveryActions({
    super.key,
    required this.state,
    required this.onClose,
  });

  final VideoExportState state;
  final VoidCallback onClose;

  // 광고를 본 직후로 치는 시간
  static const Duration _justSawAdWindow = Duration(minutes: 3);

  bool _canOfferAdFree(WidgetRef ref) {
    final DateTime? shownAt = ref
        .watch(adCoordinatorProvider)
        .lastFullScreenAdAt;
    return !ref.watch(featureAccessProvider).isAdFree &&
        shownAt != null &&
        DateTime.now().difference(shownAt) < _justSawAdWindow;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoExportNotifier notifier = ref.read(videoExportProvider.notifier);
    final VideoExportDeliveryNotice notice = state.deliveryNotice;
    final bool hasFailureNotice =
        notice != VideoExportDeliveryNotice.none &&
        notice != VideoExportDeliveryNotice.savedToGallery;
    final AppLocalizations texts = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (hasFailureNotice) ...<Widget>[
          Text(
            EditorExportTexts.deliveryNoticeOf(texts, notice),
            textAlign: TextAlign.center,
            style: BsTypography.body.copyWith(color: BsColors.textSecondary),
          ),
          const SizedBox(height: BsSpacing.lg),
        ],
        if (!state.isSavedToGallery) ...<Widget>[
          BsPillButton(
            label: texts.commonSaveToGallery,
            isExpanded: true,
            isPrimary: true,
            onPressed: notifier.saveToGallery,
          ),
          const SizedBox(height: BsSpacing.sm),
        ],
        BsPillButton(
          label: texts.commonShare,
          isExpanded: true,
          isPrimary: state.isSavedToGallery,
          onPressed: notifier.share,
        ),
        if (ref.watch(isProOfferedProvider) &&
            _canOfferAdFree(ref)) ...<Widget>[
          const SizedBox(height: BsSpacing.sm),
          BsPillButton(
            label: texts.editorGoAdFree,
            isExpanded: true,
            isTextOnly: true,
            onPressed: () => unawaited(showProOfferSheet(context, ref)),
          ),
        ],
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.commonClose,
          isExpanded: true,
          isTextOnly: true,
          onPressed: onClose,
        ),
      ],
    );
  }
}
