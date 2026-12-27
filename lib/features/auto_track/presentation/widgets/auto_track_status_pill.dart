import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_pill.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 자동 감지 결과 알약: 자동 궤적 적용, 결과 알림 (분석 중·대기·실패는 편집 화면 분석 상태 카드, 후보로 궤적 만들기는 영상 아래 타구 줄)
class AutoTrackStatusPill extends StatelessWidget {
  const AutoTrackStatusPill({
    super.key,
    required this.state,
    required this.onApplyPressed,
    required this.onDismissPressed,
    this.offeredCount = 0,
    this.isReplacement = false,
  });

  final AutoTrackState state;
  final VoidCallback onApplyPressed;
  final VoidCallback onDismissPressed;

  /// 적용을 물을 타구 수, 모두 지금 선을 바꾸는 것인지
  final int offeredCount;
  final bool isReplacement;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child:
          _buildPill(AppLocalizations.of(context)) ?? const SizedBox.shrink(),
    );
  }

  /// 표시할 알약 (없으면 null). 우선순위: 적용 대기 > 알림
  Widget? _buildPill(AppLocalizations texts) {
    if (state.status == AutoTrackStatus.awaitingApply) {
      return BsStatusPill(
        key: const ValueKey<String>('apply'),
        label: isReplacement
            ? texts.analysisStatusReplaceAuto
            : texts.analysisStatusApplyAuto(offeredCount),
        closeSemanticLabel: texts.commonClose,
        icon: Icons.auto_awesome_rounded,
        onPressed: onApplyPressed,
        onClosePressed: onDismissPressed,
      );
    }
    return switch (state.notice) {
      AutoTrackNotice.shotsApplied => BsStatusPill(
        key: const ValueKey<String>('applied'),
        label: texts.analysisStatusShotCount(state.noticeCount),
        icon: Icons.check_rounded,
      ),
      AutoTrackNotice.pickedPointsFound => BsStatusPill(
        key: const ValueKey<String>('pickedPoints'),
        label: texts.analysisStatusPointCount(state.noticeCount),
        icon: Icons.check_rounded,
      ),
      AutoTrackNotice.possiblesMarked => BsStatusPill(
        key: const ValueKey<String>('possibles'),
        label: texts.analysisStatusPossibleCount(state.noticeCount),
      ),
      AutoTrackNotice.notFound => BsStatusPill(
        key: const ValueKey<String>('notFound'),
        label: texts.analysisStatusImpactNotFound,
      ),
      AutoTrackNotice.none => null,
    };
  }
}
