import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_analysis_progress.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/presentation/design/components/bs_tile_badge.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 격자 칸 분석 상태 (영상 가림 최소): 아래 얇은 막대 + 왼쪽 아래 작은 표시
/// 분석 중 = 진행 막대, 대기 = 칸 어둡게 + 빈 막대 + 시계, 실패 = 위험 색 막대 + "실패", 멈춤 = 칸 어둡게 + "멈춤" 딱지, 후보만·못 찾음·적용 대기 = 작은 딱지
/// 타구를 찾아 궤적이 그려진 샷과 분석 기록이 없는 샷은 아무것도 없음
class ShotAnalysisStatusOverlay extends ConsumerWidget {
  const ShotAnalysisStatusOverlay({super.key, required this.shot});

  final Shot shot;

  static const String waitingSemanticLabel = '분석 대기';
  static const String failedLabel = '실패';
  static const String pausedLabel = '멈춤';
  static const String notFoundLabel = '못 찾음';
  static const String pendingFlightsLabel = '적용 대기';

  static String formatPossibleLabel(int possibleShotCount) =>
      '후보 $possibleShotCount개';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShotAnalysisProgress? analysisProgress = ref.watch(
      shotAnalysisProgressProvider.select(
        (Map<String, ShotAnalysisProgress> progressByShotId) =>
            progressByShotId[shot.id],
      ),
    );
    final _TileAnalysisState tileState = _resolveState(analysisProgress);
    final Duration switchDuration = BsMotion.resolve(context, BsMotion.normal);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // 대기 덮개: 장면 형태는 보이게 어둡게만
        IgnorePointer(
          child: AnimatedOpacity(
            opacity:
                tileState == _TileAnalysisState.waiting ||
                    tileState == _TileAnalysisState.paused
                ? 1
                : 0,
            duration: switchDuration,
            curve: BsMotion.curve,
            child: const ColoredBox(color: BsColors.waitingTileDim),
          ),
        ),
        Positioned(
          left: BsSpacing.xs,
          bottom: BsSpacing.xs + BsSizes.progressBarThickness,
          right: BsSpacing.xs,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: AnimatedSwitcher(
              duration: switchDuration,
              switchInCurve: BsMotion.curve,
              switchOutCurve: BsMotion.curve,
              child: _buildMark(tileState),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedOpacity(
            opacity: _hasBar(tileState) ? 1 : 0,
            duration: switchDuration,
            curve: BsMotion.curve,
            child: BsLinearProgress(
              progress: switch (tileState) {
                _TileAnalysisState.analyzing => analysisProgress?.progress,
                _TileAnalysisState.failed => 1,
                _ => null,
              },
              isDanger: tileState == _TileAnalysisState.failed,
            ),
          ),
        ),
      ],
    );
  }

  static bool _hasBar(_TileAnalysisState tileState) =>
      tileState == _TileAnalysisState.analyzing ||
      tileState == _TileAnalysisState.waiting ||
      tileState == _TileAnalysisState.failed;

  /// 표시 상태. 우선순위: 진행 중인 작업 > 저장된 분석 기록
  _TileAnalysisState _resolveState(ShotAnalysisProgress? analysisProgress) {
    if (analysisProgress?.progress != null) return _TileAnalysisState.analyzing;
    final ShotAnalysis? analysis = shot.analysis;
    if (analysisProgress == null &&
        (analysis?.isPausedByInterruptions ?? false)) {
      return _TileAnalysisState.paused;
    }
    if (analysisProgress != null ||
        analysis?.status == ShotAnalysisStatus.pending) {
      return _TileAnalysisState.waiting;
    }
    if (analysis == null) return _TileAnalysisState.none;
    if (analysis.status == ShotAnalysisStatus.failed) {
      return _TileAnalysisState.failed;
    }
    if (analysis.pendingFlights.isNotEmpty) {
      return _TileAnalysisState.pendingFlights;
    }
    if (analysis.confirmedShotCount > 0) return _TileAnalysisState.none;
    return analysis.possibleShotCount > 0
        ? _TileAnalysisState.possibles
        : _TileAnalysisState.notFound;
  }

  /// 왼쪽 아래 작은 표시 (없으면 빈 자리)
  Widget _buildMark(_TileAnalysisState tileState) {
    return switch (tileState) {
      _TileAnalysisState.waiting => const Icon(
        Icons.schedule_rounded,
        key: ValueKey<String>('waiting'),
        size: BsSizes.iconSmall,
        color: BsColors.textPrimary,
        semanticLabel: waitingSemanticLabel,
        shadows: <Shadow>[
          Shadow(color: BsColors.handleOutline, blurRadius: BsSpacing.xs),
        ],
      ),
      _TileAnalysisState.paused => const BsTileBadge(
        key: ValueKey<String>('paused'),
        label: pausedLabel,
        icon: Icons.play_arrow_rounded,
      ),
      _TileAnalysisState.failed => const BsTileBadge(
        key: ValueKey<String>('failed'),
        label: failedLabel,
        icon: Icons.error_outline_rounded,
        isDanger: true,
      ),
      _TileAnalysisState.pendingFlights => const BsTileBadge(
        key: ValueKey<String>('pendingFlights'),
        label: pendingFlightsLabel,
        icon: Icons.auto_fix_high_rounded,
      ),
      _TileAnalysisState.possibles => BsTileBadge(
        key: const ValueKey<String>('possibles'),
        label: formatPossibleLabel(shot.analysis?.possibleShotCount ?? 0),
      ),
      _TileAnalysisState.notFound => const BsTileBadge(
        key: ValueKey<String>('notFound'),
        label: notFoundLabel,
        icon: Icons.remove_rounded,
      ),
      _TileAnalysisState.analyzing || _TileAnalysisState.none =>
        const SizedBox.shrink(key: ValueKey<String>('none')),
    };
  }
}

/// 칸 분석 표시 상태
enum _TileAnalysisState {
  none,
  waiting,
  analyzing,
  paused,
  failed,
  pendingFlights,
  possibles,
  notFound,
}
