import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/application/promo_code_controller.dart';
import 'package:ballpen_shot/features/pro/presentation/promo_code_labels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_flowing_lines.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pro_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 설정 맨 위 PRO 카드: 무료는 안내 시트, 구매자는 이용 중 표시
class SettingsProSection extends ConsumerWidget {
  const SettingsProSection({super.key, this.onPickLines});

  // 설명 글이 차지하는 카드 안쪽 폭 비율
  static const double _statusWidthFraction = 0.6;
  // 이 배율을 넘으면 글자가 선 그림까지 뻗음
  static const double _shadeTextScale = 1.15;

  // 구매 직후 '선 고르러 가기'
  final VoidCallback? onPickLines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isPro = ref.watch(featureAccessProvider).isPro;
    // 설정 화면에서 바로 연 코드 시트(iOS)로 열렸으면 PRO 시트로 열린 순간을 보여 줌
    ref.listen<PromoCodeStatus>(promoCodeProvider, (_, PromoCodeStatus next) {
      final bool isOnTop = ModalRoute.of(context)?.isCurrent ?? false;
      if (next == PromoCodeStatus.opened && isOnTop) {
        unawaited(showProOfferSheet(context, ref, onPickLines: onPickLines));
      }
    });
    final String title =
        '${AppLocalizations.of(context).appName} ${BsProMark.label}';
    final String statusText = isPro
        ? AppLocalizations.of(context).proInUse
        : AppLocalizations.of(
            context,
          ).proSettingsOffer(trajectoryPresets.length);
    final Widget card = ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.card),
      child: ColoredBox(
        color: BsColors.proCard,
        child: Stack(
          children: <Widget>[
            const Positioned.fill(child: ProFlowingLines()),
            // 큰 글자에서 선이 글자를 지나가지 않게 왼쪽을 바탕색으로 덮음
            if (MediaQuery.textScalerOf(context).scale(1) > _shadeTextScale)
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      stops: <double>[0.65, 0.9],
                      colors: <Color>[BsColors.proCard, BsColors.proCardClear],
                    ),
                  ),
                ),
              ),
            // 누름 영역 안에서도 화면 폭을 다 씀
            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: double.infinity,
                minHeight: BsSizes.proCardHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.all(BsSpacing.cardInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const BsProMark(height: BsSizes.proMarkHeight),
                    const SizedBox(height: BsSpacing.xl),
                    BsWordText(title, style: BsTypography.sectionTitle),
                    const SizedBox(height: BsSpacing.xxs),
                    // 긴 번역이 오른쪽 선 그림까지 뻗지 않게 폭 제한
                    FractionallySizedBox(
                      widthFactor: _statusWidthFraction,
                      child: BsWordText(statusText, style: BsTypography.meta),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    // 아래 여백은 이 묶음이 가짐: PRO 가 없는 빌드의 첫 묶음 위치는 그대로
    final Widget entry = isPro
        ? Semantics(
            label: '$title, $statusText',
            excludeSemantics: true,
            child: card,
          )
        : BsPressable(
            semanticLabel: '$title, $statusText',
            pressedScale: BsMotion.surfacePressedScale,
            onPressed: () => unawaited(
              showProOfferSheet(context, ref, onPickLines: onPickLines),
            ),
            child: card,
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: BsSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[entry, if (!isPro) ..._buildCodeRow(context, ref)],
      ),
    );
  }

  /// 코드 줄 + 안내: Android 는 PRO 시트를 입력 상태로, iOS 는 바로 Apple 시트
  List<Widget> _buildCodeRow(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final String? message = toPromoCodeMessage(
      texts,
      ref.watch(promoCodeProvider),
    );
    return <Widget>[
      const SizedBox(height: BsSpacing.sm),
      BsCardGroup(
        children: <Widget>[
          BsListRow(
            title: texts.proCodeRow,
            onPressed: () => unawaited(
              defaultTargetPlatform == TargetPlatform.android
                  ? showProOfferSheet(
                      context,
                      ref,
                      onPickLines: onPickLines,
                      isCodeEntryOpen: true,
                    )
                  : ref.read(promoCodeProvider.notifier).start(),
            ),
          ),
        ],
      ),
      if (message != null) ...<Widget>[
        const SizedBox(height: BsSpacing.xs),
        BsWordText(
          message,
          textAlign: TextAlign.center,
          style: BsTypography.meta,
        ),
      ],
    ];
  }
}
