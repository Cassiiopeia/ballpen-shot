import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_hero.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 평생 이용권 안내 시트 열기 (설정, 저장 완료, 잠긴 선, 하루 한도가 같이 씀). 반환: 닫을 때 PRO 여부
Future<bool> showProOfferSheet(BuildContext context, WidgetRef ref) async {
  unawaited(ref.read(proPurchaseProvider.notifier).loadPrice());
  await showBsBottomSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) => const ProOfferSheet(),
  );
  return context.mounted && ref.read(featureAccessProvider).isPro;
}

/// 선 미리보기 + 비교표 + 가격 버튼 + 구매 복원. 구매가 확인되면 완료 상태로 바뀜
class ProOfferSheet extends ConsumerWidget {
  const ProOfferSheet({super.key});

  static const String title = '볼핀샷 PRO';
  static const String subtitle = '한 번 결제하면 계속 써요';
  static const String ownedTitle = 'PRO를 쓰고 있어요';
  static const String restoreLabel = '구매 복원';
  static const String retryPriceLabel = '가격 다시 불러오기';
  static const String doneLabel = '확인';
  static const String pendingLabel = '결제 대기 중';
  static const String loadingLabel = '가격 불러오는 중';
  static const String unavailableMessage = '지금은 살 수 없어요.\n인터넷 연결을 확인해 주세요.';

  static String formatBuyLabel(String price) => '$price에 평생 이용';

  static const Map<ProNotice, String> noticeMessages = <ProNotice, String>{
    ProNotice.pending: '결제를 기다리고 있어요.\n끝나면 자동으로 열려요.',
    ProNotice.failed: '결제하지 못했어요.\n다시 시도해 주세요.',
    ProNotice.restoreNotFound: '이 계정에는 구매한 내역이 없어요.',
    ProNotice.restoreFailed: '구매 내역을 확인하지 못했어요.\n인터넷 연결을 확인해 주세요.',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ProPurchaseState purchase = ref.watch(proPurchaseProvider);
    final bool isPro = ref.watch(featureAccessProvider).isPro;
    final ProPurchaseController controller = ref.read(
      proPurchaseProvider.notifier,
    );
    final String? price = purchase.price;
    final String? message =
        noticeMessages[purchase.isPending
            ? ProNotice.pending
            : purchase.notice] ??
        (price == null && !purchase.isPriceLoading && !isPro
            ? unavailableMessage
            : null);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 낮은 화면·큰 글자에서는 위쪽만 스크롤, 버튼은 항상 보임
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // 마스코트는 구매 완료, 구매 전에는 만들 수 있는 결과
                if (isPro)
                  const Center(
                    child: BsIllustration(
                      kind: BsIllustrationKind.taskSucceeded,
                      size: BsSizes.sheetIllustration,
                    ),
                  )
                else
                  const ProHero(),
                const SizedBox(height: BsSpacing.md),
                BsHeadline(isPro ? ownedTitle : title),
                if (!isPro) ...<Widget>[
                  const SizedBox(height: BsSpacing.xs),
                  _centered(subtitle),
                ],
                const SizedBox(height: BsSpacing.lg),
                const ProComparisonTable(),
              ],
            ),
          ),
        ),
        if (message != null) ...<Widget>[
          const SizedBox(height: BsSpacing.md),
          _centered(message),
        ],
        const SizedBox(height: BsSpacing.xl),
        if (isPro) ...<Widget>[
          BsPillButton(
            label: doneLabel,
            isExpanded: true,
            isPrimary: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ] else ...<Widget>[
          BsPillButton(
            label: switch ((price, purchase.isPriceLoading)) {
              _ when purchase.isPending => pendingLabel,
              (_, true) => loadingLabel,
              (null, _) => retryPriceLabel,
              (final String loaded, _) => formatBuyLabel(loaded),
            },
            isExpanded: true,
            isPrimary: true,
            // 대기 중에는 다시 결제할 수 없음 (중복 결제 방지)
            onPressed:
                purchase.isPending || purchase.isBusy || purchase.isPriceLoading
                ? null
                : price == null
                ? controller.loadPrice
                : controller.buy,
          ),
          const SizedBox(height: BsSpacing.sm),
          BsPillButton(
            label: restoreLabel,
            isExpanded: true,
            isTextOnly: true,
            onPressed: purchase.isBusy ? null : controller.restore,
          ),
        ],
      ],
    );
  }

  static Widget _centered(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: BsTypography.body.copyWith(color: BsColors.textSecondary),
  );
}

/// 무료·PRO 비교표: 줄은 FeatureAccess.comparisonRows 한 곳
class ProComparisonTable extends StatelessWidget {
  const ProComparisonTable({super.key});

  static const String freeHeader = '무료';
  static const String proHeader = 'PRO';
  // 열 너비 비율: 항목 : 무료 : PRO
  static const Map<int, TableColumnWidth> _columnWidths =
      <int, TableColumnWidth>{
        0: FlexColumnWidth(5),
        1: FlexColumnWidth(3),
        2: FlexColumnWidth(3),
      };

  @override
  Widget build(BuildContext context) {
    return Table(
      columnWidths: _columnWidths,
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: const TableBorder(
        horizontalInside: BorderSide(color: BsColors.separatorLine),
      ),
      children: <TableRow>[
        TableRow(
          children: <Widget>[
            const SizedBox.shrink(),
            _buildCell(freeHeader, BsColors.textMeta),
            _buildProCell(_buildCell(proHeader, BsColors.textPrimary)),
          ],
        ),
        for (final ProComparisonRow row in FeatureAccess.comparisonRows)
          TableRow(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: BsSpacing.sm),
                child: Text(row.label, style: BsTypography.label),
              ),
              _buildValue(row.free, BsColors.textMeta),
              _buildProCell(_buildValue(row.pro, BsColors.textPrimary)),
            ],
          ),
      ],
    );
  }

  Widget _buildProCell(Widget child) =>
      ColoredBox(color: BsColors.card, child: child);

  /// 값 칸: '됨'은 체크, 없으면 가로줄
  Widget _buildValue(String? value, Color color) {
    if (value == FeatureAccess.included) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: BsSpacing.sm),
        child: Icon(
          Icons.check_rounded,
          size: BsSizes.iconSmall,
          color: color,
          semanticLabel: FeatureAccess.included,
        ),
      );
    }
    return _buildCell(value ?? '–', color);
  }

  Widget _buildCell(String text, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: BsSpacing.sm),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: BsTypography.label.copyWith(color: color),
    ),
  );
}
