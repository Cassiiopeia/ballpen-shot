import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/app_brand.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_burst_scene.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_comparison_table.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_feature_cards.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_shot_stack.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pro_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrolled_top_scrim.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 평생 이용권 안내 시트 열기 (설정, 저장 완료, 잠긴 선, 하루 한도가 같이 씀). 반환: 닫을 때 PRO 여부
/// isFromLineChoice: 선을 고르던 자리에서 열림, onPickLines: 구매 직후 선 고르기 화면으로 이동
Future<bool> showProOfferSheet(
  BuildContext context,
  WidgetRef ref, {
  bool isFromLineChoice = false,
  VoidCallback? onPickLines,
}) async {
  unawaited(ref.read(proPurchaseProvider.notifier).loadPrice());
  bool shouldPickLines = false;
  await showBsBottomSheet<void>(
    context: context,
    isFullBleed: true,
    builder: (BuildContext sheetContext) => ProOfferSheet(
      doneLabel: isFromLineChoice || onPickLines != null
          ? ProOfferSheet.pickLinesLabel
          : ProOfferSheet.doneConfirmLabel,
      onDone: () {
        shouldPickLines = true;
        Navigator.of(sheetContext).pop();
      },
      canPostpone: onPickLines != null,
    ),
  );
  if (shouldPickLines && context.mounted) onPickLines?.call();
  return context.mounted && ref.read(featureAccessProvider).isPro;
}

/// 쌓이는 선 장면 + 큰 그림 + 비교표 + 고정 구매 줄. 구매가 확인되면 축하 화면으로 바뀜
class ProOfferSheet extends ConsumerWidget {
  const ProOfferSheet({
    super.key,
    required this.doneLabel,
    required this.onDone,
    this.canPostpone = false,
  });

  static const String subtitle = '한 번 결제하면 계속 써요';
  static const String ownedTitle = 'PRO가 열렸어요';
  static const String ownedSubtitle = '선 모양과 분석을 마음껏 써요';
  static const String restoreLabel = '구매 복원';
  static const String retryPriceLabel = '가격 다시 불러오기';
  static const String doneConfirmLabel = '확인';
  static const String pickLinesLabel = '선 고르러 가기';
  static const String postponeLabel = '나중에';
  static const String pendingLabel = '결제 대기 중';
  static const String loadingLabel = '가격 불러오는 중';
  static const String unavailableMessage = '지금은 살 수 없어요.\n인터넷 연결을 확인해 주세요.';
  // 낮은 화면에서 장면이 차지하는 높이 상한 (화면 높이 비율)
  static const double _sceneHeightFraction = 0.42;

  static String formatBuyLabel(String price) => '$price에 평생 이용';

  static const Map<ProNotice, String> noticeMessages = <ProNotice, String>{
    ProNotice.pending: '결제를 기다리고 있어요.\n끝나면 자동으로 열려요.',
    ProNotice.failed: '결제하지 못했어요.\n다시 시도해 주세요.',
    ProNotice.restoreNotFound: '이 계정에는 구매한 내역이 없어요.',
    ProNotice.restoreFailed: '구매 내역을 확인하지 못했어요.\n인터넷 연결을 확인해 주세요.',
  };

  final String doneLabel;
  final VoidCallback onDone;
  // true: 선 고르기로 가지 않고 닫는 버튼도 둠
  final bool canPostpone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isPro = ref.watch(featureAccessProvider).isPro;
    return isPro ? _buildOwned(context) : _buildOffer(context, ref);
  }

  Widget _buildOffer(BuildContext context, WidgetRef ref) {
    final double sceneHeight = math.min(
      BsSizes.proHeroHeight,
      MediaQuery.sizeOf(context).height * _sceneHeightFraction,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 낮은 화면·큰 글자에서는 위쪽만 스크롤, 구매 버튼은 항상 보임
        Flexible(
          child: Stack(
            children: <Widget>[
              BsScrolledTopScrim(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SizedBox(
                        height: sceneHeight,
                        child: const ProShotStack(),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(BsSpacing.screenEdge),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            const _BrandTitle(),
                            const SizedBox(height: BsSpacing.xs),
                            Text(subtitle, style: _subtitleStyle),
                            const SizedBox(height: BsSpacing.lg),
                            const ProFeatureCards(),
                            const SizedBox(height: BsSpacing.md),
                            const ProComparisonTable(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: BsSpacing.lg,
                right: BsSpacing.md,
                child: BsIconButton(
                  icon: Icons.close_rounded,
                  semanticLabel: BsLabels.close,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
        _buildBuyBar(context, ref),
      ],
    );
  }

  static final TextStyle _subtitleStyle = BsTypography.body.copyWith(
    color: BsColors.textSecondary,
  );

  Widget _buildBuyBar(BuildContext context, WidgetRef ref) {
    final ProPurchaseState purchase = ref.watch(proPurchaseProvider);
    final ProPurchaseController controller = ref.read(
      proPurchaseProvider.notifier,
    );
    final String? price = purchase.price;
    final ProNotice notice = purchase.isPending
        ? ProNotice.pending
        : purchase.notice;
    final String? message = notice == ProNotice.restoreChecking
        ? AppLocalizations.of(context).proNoticeRestoreChecking
        : noticeMessages[notice] ??
              (price == null && !purchase.isPriceLoading
                  ? unavailableMessage
                  : null);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BsSpacing.screenEdge,
        BsSpacing.sm,
        BsSpacing.screenEdge,
        BsSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (message != null) ...<Widget>[
            Text(
              message,
              textAlign: TextAlign.center,
              style: BsTypography.meta,
            ),
            const SizedBox(height: BsSpacing.sm),
          ],
          BsPillButton(
            label: switch ((price, purchase.isPriceLoading)) {
              _ when purchase.isPending => pendingLabel,
              (_, true) => loadingLabel,
              (null, _) => retryPriceLabel,
              (final String loaded, _) => formatBuyLabel(loaded),
            },
            isExpanded: true,
            isPrimary: true,
            // 큰 글자에서 가격이 잘리지 않게 줄여서 맞춤
            shouldShrinkLabel: true,
            // 대기 중에는 다시 결제할 수 없음 (중복 결제 방지)
            onPressed:
                purchase.isPending || purchase.isBusy || purchase.isPriceLoading
                ? null
                : price == null
                ? controller.loadPrice
                : controller.buy,
          ),
          BsPillButton(
            label: restoreLabel,
            isExpanded: true,
            isTextOnly: true,
            onPressed: purchase.isBusy ? null : controller.restore,
          ),
        ],
      ),
    );
  }

  Widget _buildOwned(BuildContext context) {
    final double sceneHeight = math.min(
      BsSizes.proCelebrationHeight,
      MediaQuery.sizeOf(context).height * _sceneHeightFraction,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(height: sceneHeight, child: const ProBurstScene()),
                const SizedBox(height: BsSpacing.xl),
                const Center(child: BsProMark(height: BsSizes.proMarkHeight)),
                const SizedBox(height: BsSpacing.md),
                const BsHeadline(ownedTitle),
                const SizedBox(height: BsSpacing.xs),
                Text(
                  ownedSubtitle,
                  textAlign: TextAlign.center,
                  style: _subtitleStyle,
                ),
                const SizedBox(height: BsSpacing.xl),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              BsPillButton(
                label: doneLabel,
                isExpanded: true,
                isPrimary: true,
                onPressed: onDone,
              ),
              if (canPostpone)
                BsPillButton(
                  label: postponeLabel,
                  isExpanded: true,
                  isTextOnly: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              const SizedBox(height: BsSpacing.sm),
            ],
          ),
        ),
      ],
    );
  }
}

/// 앱 이름 + PRO 표식
class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  @override
  Widget build(BuildContext context) {
    return const Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: BsSpacing.sm,
      children: <Widget>[
        Text(AppBrand.displayName, style: BsTypography.headline),
        BsProMark(height: BsSizes.proMarkHeight),
      ],
    );
  }
}
