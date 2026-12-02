import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_pill.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';

/// 자동 감지 상태 알약: 분석 중(단계·진행률·취소), 자동 궤적 적용, 후보로 궤적 만들기, 결과 알림
class AutoTrackStatusPill extends StatelessWidget {
  const AutoTrackStatusPill({
    super.key,
    required this.state,
    required this.onCancelPressed,
    required this.onApplyPressed,
    required this.onDismissPressed,
    required this.onCreateFromPossiblePressed,
    required this.onPossibleDismissPressed,
  });

  final AutoTrackState state;
  final VoidCallback onCancelPressed;
  final VoidCallback onApplyPressed;
  final VoidCallback onDismissPressed;
  final VoidCallback onCreateFromPossiblePressed;
  final VoidCallback onPossibleDismissPressed;

  static const String _applyLabel = '자동 궤적 적용';
  static const String _createLabel = '궤적 만들기';
  static const String _notFoundLabel = '임팩트를 찾지 못했어요';
  static const String _failedLabel = '영상을 분석하지 못했어요';

  static String toStageLabel(AutoTrackStage stage) => switch (stage) {
    AutoTrackStage.readingSound => '소리 분석 중',
    AutoTrackStage.findingImpact => '임팩트 찾는 중',
    AutoTrackStage.buildingTrajectory => '궤적 계산 중',
  };

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: _buildPill() ?? const SizedBox.shrink(),
    );
  }

  /// 표시할 알약 (없으면 null). 우선순위: 분석 중 > 적용 대기 > 선택한 후보 > 알림
  Widget? _buildPill() {
    if (state.status == AutoTrackStatus.analyzing) {
      return BsStatusPill(
        key: const ValueKey<String>('analyzing'),
        label: toStageLabel(state.stage),
        valueLabel: PercentLabelFormatter.format(state.progress),
        progress: state.progress,
        onClosePressed: onCancelPressed,
        closeSemanticLabel: BsLabels.cancelAnalysis,
      );
    }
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
    if (state.selectedPossible != null) {
      return BsStatusPill(
        key: const ValueKey<String>('create'),
        label: _createLabel,
        icon: Icons.add_rounded,
        onPressed: onCreateFromPossiblePressed,
        onClosePressed: onPossibleDismissPressed,
      );
    }
    return switch (state.notice) {
      AutoTrackNotice.shotsApplied => BsStatusPill(
        key: const ValueKey<String>('applied'),
        label: '타구 ${state.noticeCount}개를 찾았어요',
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
      AutoTrackNotice.failed => const BsStatusPill(
        key: ValueKey<String>('failed'),
        label: _failedLabel,
      ),
      AutoTrackNotice.none => null,
    };
  }
}
