import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_ball_count.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 오늘 분석 안내: 공 > 남은 수만큼만 시작(나머지는 분석 전) 또는 다 씀(다시 열리는 때) > PRO 보기. 반환: 닫을 때 제한이 풀렸는지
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

  /// 다시 열리는 때 > "내일 0시에 다시 열려요" (시계를 뒤로 돌린 경우는 날짜로)
  static String formatResetLine(
    AppLocalizations texts,
    DateTime resetAt,
    DateTime now,
  ) {
    final bool isTomorrow =
        resetAt == DateTime(now.year, now.month, now.day + 1);
    return isTomorrow ? texts.limitResetTomorrow : texts.limitResetOn(resetAt);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final DateTime now = ref.watch(currentTimeProvider)();
    final DateTime resetAt = ref
        .watch(dailyAnalysisCountProvider)
        .rolledTo(now)
        .resetAt;
    final int remaining = ref.watch(remainingAnalysisCountProvider) ?? 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: ExcludeSemantics(
            child: BsBallCount(
              remaining: remaining,
              total: FeatureAccess.freeDailyAnalysisCount,
              ballSize: BsSizes.countBallLarge,
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.lg),
        BsHeadline(
          remaining > 0
              ? texts.limitStartingOnlyTitle(remaining)
              : texts.limitTitle(FeatureAccess.freeDailyAnalysisCount),
        ),
        const SizedBox(height: BsSpacing.xs),
        BsWordText(
          remaining > 0
              ? texts.limitStartingRest
              : formatResetLine(texts, resetAt, now),
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xl),
        BsPillButton(
          label: texts.limitOffer(texts.appName),
          isExpanded: true,
          isPrimary: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          // 남은 수가 있으면 닫은 뒤 그만큼 시작
          label: remaining > 0 ? texts.commonConfirm : texts.commonClose,
          isExpanded: true,
          isTextOnly: true,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
