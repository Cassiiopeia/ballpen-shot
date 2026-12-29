import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/daily_analysis_count.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/analysis_limit/application/remaining_analysis_provider.dart';
import 'package:ballpen_shot/features/analysis_limit/presentation/daily_limit_sheet.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_ball_count.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pro_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 홈 머리의 남은 분석 표시: 무료는 골프공(누르면 안내 시트), PRO 는 PRO 표식, 제한이 없으면 없음
class RemainingAnalysisCounter extends ConsumerStatefulWidget {
  const RemainingAnalysisCounter({super.key});

  @override
  ConsumerState<RemainingAnalysisCounter> createState() =>
      _RemainingAnalysisCounterState();
}

class _RemainingAnalysisCounterState
    extends ConsumerState<RemainingAnalysisCounter> {
  // 저장값을 읽기 전에는 그리지 않음 (가득 찼다가 꺼지는 모습 방지)
  late final Future<void> _restored = ref
      .read(dailyAnalysisCountProvider.notifier)
      .restored;

  @override
  Widget build(BuildContext context) {
    final bool isPro = ref.watch(
      featureAccessProvider.select((FeatureAccess access) => access.isPro),
    );
    if (isPro) {
      return const SizedBox(
        height: BsSizes.touchTarget,
        child: Center(widthFactor: 1, child: BsProMark()),
      );
    }
    final int? remaining = ref.watch(remainingAnalysisCountProvider);
    if (remaining == null) return const SizedBox.shrink();
    return FutureBuilder<void>(
      future: _restored,
      builder: (BuildContext context, AsyncSnapshot<void> snapshot) =>
          snapshot.connectionState == ConnectionState.done
          ? _buildBalls(context, remaining)
          : const SizedBox(height: BsSizes.touchTarget),
    );
  }

  Widget _buildBalls(BuildContext context, int remaining) {
    const int total = FeatureAccess.freeDailyAnalysisCount;
    return BsPressable(
      semanticLabel: AppLocalizations.of(
        context,
      ).limitCountSemantics(total, remaining),
      onPressed: () => showDailyLimitSheet(context, ref),
      child: SizedBox(
        height: BsSizes.touchTarget,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
          child: Center(
            widthFactor: 1,
            child: BsBallCount(remaining: remaining, total: total),
          ),
        ),
      ),
    );
  }
}
