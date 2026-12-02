import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_pill.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 자동 감지 상태 알약: 분석 중(진행률·취소), 자동 궤적 적용(적용·닫기), 찾음·못 찾음 알림
class AutoTrackStatusPill extends StatelessWidget {
  const AutoTrackStatusPill({
    super.key,
    required this.state,
    required this.onCancelPressed,
    required this.onApplyPressed,
    required this.onDismissPressed,
  });

  final AutoTrackState state;
  final VoidCallback onCancelPressed;
  final VoidCallback onApplyPressed;
  final VoidCallback onDismissPressed;

  static const String _analyzingLabel = '임팩트 찾는 중';
  static const String _cancelLabel = '분석 취소';
  static const String _applyLabel = '자동 궤적 적용';
  static const String _foundLabel = '임팩트를 찾았어요';
  static const String _notFoundLabel = '임팩트를 찾지 못했어요';
  static const int _percentScale = 100;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: _buildPill() ?? const SizedBox.shrink(),
    );
  }

  /// 표시할 알약 (없으면 null). 단계가 알림보다 우선
  Widget? _buildPill() {
    switch (state.status) {
      case AutoTrackStatus.analyzing:
        return BsStatusPill(
          key: const ValueKey<String>('analyzing'),
          label: _analyzingLabel,
          valueLabel: '${(state.progress * _percentScale).round()}%',
          progress: state.progress,
          onClosePressed: onCancelPressed,
          closeSemanticLabel: _cancelLabel,
        );
      case AutoTrackStatus.awaitingApply:
        return BsStatusPill(
          key: const ValueKey<String>('apply'),
          label: _applyLabel,
          icon: Icons.auto_awesome_rounded,
          onPressed: onApplyPressed,
          onClosePressed: onDismissPressed,
        );
      case AutoTrackStatus.reviewing:
      case AutoTrackStatus.idle:
        break;
    }
    return switch (state.notice) {
      AutoTrackNotice.impactFound => const BsStatusPill(
        key: ValueKey<String>('found'),
        label: _foundLabel,
        icon: Icons.check_rounded,
      ),
      AutoTrackNotice.impactNotFound => const BsStatusPill(
        key: ValueKey<String>('notFound'),
        label: _notFoundLabel,
      ),
      AutoTrackNotice.none => null,
    };
  }
}
