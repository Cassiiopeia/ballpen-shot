import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_pill.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 자동 감지 결과 알약: 자동 궤적 적용, 결과 알림 (분석 중·대기·실패는 편집 화면 분석 상태 카드, 후보로 궤적 만들기는 영상 아래 타구 줄)
class AutoTrackStatusPill extends StatelessWidget {
  const AutoTrackStatusPill({
    super.key,
    required this.state,
    required this.onApplyPressed,
    required this.onDismissPressed,
  });

  final AutoTrackState state;
  final VoidCallback onApplyPressed;
  final VoidCallback onDismissPressed;

  static const String _applyLabel = '자동 궤적 적용';
  static const String _notFoundLabel = '임팩트를 찾지 못했어요';

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: _buildPill() ?? const SizedBox.shrink(),
    );
  }

  /// 표시할 알약 (없으면 null). 우선순위: 적용 대기 > 알림
  Widget? _buildPill() {
    if (state.status == AutoTrackStatus.awaitingApply) {
      return BsStatusPill(
        key: const ValueKey<String>('apply'),
        label: _applyLabel,
        valueLabel: '${state.confirmedShots.length}',
        icon: Icons.auto_awesome_rounded,
        onPressed: onApplyPressed,
        onClosePressed: onDismissPressed,
      );
    }
    return switch (state.notice) {
      AutoTrackNotice.shotsApplied => BsStatusPill(
        key: const ValueKey<String>('applied'),
        label: '타구 ${state.noticeCount}개를 찾았어요',
        icon: Icons.check_rounded,
      ),
      AutoTrackNotice.pickedPointsFound => BsStatusPill(
        key: const ValueKey<String>('pickedPoints'),
        label: '점 ${state.noticeCount}개 찾았어요',
        icon: Icons.check_rounded,
      ),
      AutoTrackNotice.possiblesMarked => BsStatusPill(
        key: const ValueKey<String>('possibles'),
        label: '임팩트 후보 ${state.noticeCount}개를 표시했어요',
      ),
      AutoTrackNotice.notFound => const BsStatusPill(
        key: ValueKey<String>('notFound'),
        label: _notFoundLabel,
      ),
      AutoTrackNotice.none => null,
    };
  }
}
