import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tile_badge.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 격자 칸의 분석 상태 딱지: 대기, 진행률, 후보만 찾음, 못 찾음, 실패, 적용 대기
/// 타구를 찾아 궤적이 그려진 샷과 분석 기록이 없는 샷은 딱지 없음
class ShotAnalysisBadge extends ConsumerWidget {
  const ShotAnalysisBadge({super.key, required this.shot});

  final Shot shot;

  static const String _waitingLabel = '대기';
  static const String _notFoundLabel = '못 찾음';
  static const String _failedLabel = '분석 실패';
  static const String _pendingFlightsLabel = '적용 대기';

  static String _formatPossibleLabel(int possibleShotCount) =>
      '후보 $possibleShotCount개';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShotAnalysisProgress? analysisProgress = ref.watch(
      shotAnalysisProgressProvider.select(
        (Map<String, ShotAnalysisProgress> progressByShotId) =>
            progressByShotId[shot.id],
      ),
    );
    return AnimatedSwitcher(
      duration: BsMotion.normal,
      switchInCurve: BsMotion.curve,
      switchOutCurve: BsMotion.curve,
      child: _buildBadge(analysisProgress) ?? const SizedBox.shrink(),
    );
  }

  /// 표시할 딱지 (없으면 null). 우선순위: 진행 중인 작업 > 저장된 분석 기록
  Widget? _buildBadge(ShotAnalysisProgress? analysisProgress) {
    final double? progress = analysisProgress?.progress;
    if (progress != null) {
      return BsTileBadge(
        key: const ValueKey<String>('analyzing'),
        label: PercentLabelFormatter.format(progress),
        progress: progress,
      );
    }
    final ShotAnalysis? analysis = shot.analysis;
    if (analysisProgress != null ||
        analysis?.status == ShotAnalysisStatus.pending) {
      return const BsTileBadge(
        key: ValueKey<String>('waiting'),
        label: _waitingLabel,
        icon: Icons.schedule_rounded,
      );
    }
    if (analysis == null) return null;
    if (analysis.status == ShotAnalysisStatus.failed) {
      return const BsTileBadge(
        key: ValueKey<String>('failed'),
        label: _failedLabel,
        icon: Icons.error_outline_rounded,
        isDanger: true,
      );
    }
    if (analysis.pendingFlights.isNotEmpty) {
      return const BsTileBadge(
        key: ValueKey<String>('pendingFlights'),
        label: _pendingFlightsLabel,
        icon: Icons.auto_fix_high_rounded,
      );
    }
    if (analysis.confirmedShotCount > 0) return null;
    return analysis.possibleShotCount > 0
        ? BsTileBadge(
            key: const ValueKey<String>('possibles'),
            label: _formatPossibleLabel(analysis.possibleShotCount),
          )
        : const BsTileBadge(
            key: ValueKey<String>('notFound'),
            label: _notFoundLabel,
          );
  }
}
