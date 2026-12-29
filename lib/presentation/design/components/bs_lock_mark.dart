import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/l10n/app_localizations.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_pro_mark.dart';

/// 잠긴 항목 표시: 무채색의 작은 PRO 꼬리표 (무지개 표식은 PRO 화면·설정 PRO 줄·홈 상태 전용)
/// 음성 안내는 '잠김'
class BsLockMark extends StatelessWidget {
  const BsLockMark({super.key});

  @override
  Widget build(BuildContext context) {
    const double height = BsSizes.proMarkSmallHeight;
    return Semantics(
      label: AppLocalizations.of(context).commonLocked,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: BsColors.raised,
          borderRadius: BorderRadius.all(Radius.circular(BsRadius.sm)),
        ),
        // 크기는 PRO 표식과 같음 (자리 계산을 같이 씀), 글자 크기 설정과 무관
        child: SizedBox(
          width: BsProMark.toWidth(height),
          height: height,
          child: Padding(
            padding: const EdgeInsets.all(BsSpacing.xxs),
            child: FittedBox(
              child: Text(
                BsProMark.label,
                style: BsTypography.label.copyWith(
                  color: BsColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
