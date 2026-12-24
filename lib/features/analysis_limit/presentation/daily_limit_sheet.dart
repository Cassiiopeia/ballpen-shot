import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 하루 분석을 다 쓴 안내: 다시 열리는 때 > PRO 보기. 반환: 닫을 때 제한이 풀렸는지
Future<bool> showDailyLimitSheet(BuildContext context, WidgetRef ref) async {
  final bool shouldShowOffer =
      await showBsBottomSheet<bool>(
        context: context,
        builder: (BuildContext sheetContext) => const DailyLimitSheet(),
      ) ??
      false;
  if (!shouldShowOffer || !context.mounted) return false;
  await showProOfferSheet(context, ref);
  return context.mounted && !ref.read(featureAccessProvider).isLimited;
}

class DailyLimitSheet extends ConsumerWidget {
  const DailyLimitSheet({super.key});

  static const String title = '오늘 3개를 다 썼어요';
  static const String offerLabel = '볼핀샷 PRO 보기';

  /// 다시 열리는 때 > "내일 0시에 다시 열려요" (시계를 뒤로 돌린 경우는 날짜로)
  static String formatResetLine(DateTime resetAt, DateTime now) {
    final bool isTomorrow =
        resetAt == DateTime(now.year, now.month, now.day + 1);
    final String day = isTomorrow ? '내일' : '${resetAt.month}월 ${resetAt.day}일';
    return '$day 0시에 다시 열려요';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime now = ref.watch(currentTimeProvider)();
    final DateTime resetAt = ref
        .watch(dailyAnalysisCountProvider)
        .rolledTo(now)
        .resetAt;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsHeadline(title),
        const SizedBox(height: BsSpacing.xs),
        Text(
          formatResetLine(resetAt, now),
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xl),
        BsPillButton(
          label: offerLabel,
          isExpanded: true,
          isPrimary: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: BsLabels.close,
          isExpanded: true,
          isTextOnly: true,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
