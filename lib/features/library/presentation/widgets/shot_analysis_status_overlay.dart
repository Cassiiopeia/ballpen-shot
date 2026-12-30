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
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 격자 칸 분석 상태 (영상 가림 최소): 아래 얇은 막대 + 왼쪽 아래 작은 표시 (영상 길이도 같은 줄에 배치)
/// 분석 중 = 진행 막대, 대기 = 칸 어둡게 + 빈 막대 + 시계, 실패 = 위험 색 막대 + "실패", 멈춤 = 칸 어둡게 + "멈춤" 딱지, 후보만·못 찾음·적용 대기 = 작은 딱지
/// 아직 분석을 시작하지 않은 샷은 "분석 전" 딱지, 타구를 찾아 궤적이 그려진 샷은 아무것도 없음
class ShotAnalysisStatusOverlay extends ConsumerWidget {
  const ShotAnalysisStatusOverlay({
    super.key,
    required this.shot,
    this.durationLabel,
  });

  final Shot shot;
  // 오른쪽 아래 영상 길이 (길이를 모르면 없음)
  final Widget? durationLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShotAnalysisProgress? analysisProgress = ref.watch(
      shotAnalysisProgressProvider.select(
        (Map<String, ShotAnalysisProgress> progressByShotId) =>
            progressByShotId[shot.id],
      ),
    );
    final AppLocalizations texts = AppLocalizations.of(context);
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
          // 표시(왼쪽)와 영상 길이(오른쪽) 한 줄, 큰 글자로 안 들어가면 길이를 표시 위에 쌓음 (#856)
          child: OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowSpacing: BsSpacing.xxs,
            overflowDirection: VerticalDirection.up,
            children: <Widget>[
              AnimatedSwitcher(
                duration: switchDuration,
                switchInCurve: BsMotion.curve,
                switchOutCurve: BsMotion.curve,
                child: _buildMark(texts, tileState),
              ),
              durationLabel ?? const SizedBox.shrink(),
            ],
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
    if (analysis == null) {
      return shot.isWaitingForAnalysis && !shot.content.hasDrawnLine
          ? _TileAnalysisState.notStarted
          : _TileAnalysisState.none;
    }
    if (analysis.status == ShotAnalysisStatus.failed) {
      return _TileAnalysisState.failed;
    }
    if (shot.unappliedPendingFlights.isNotEmpty) {
      return _TileAnalysisState.pendingFlights;
    }
    if (analysis.confirmedShotCount > 0) return _TileAnalysisState.none;
    if (analysis.possibleShotCount > 0) return _TileAnalysisState.possibles;
    return shot.content.hasDrawnLine
        ? _TileAnalysisState.none
        : _TileAnalysisState.notFound;
  }

  /// 왼쪽 아래 작은 표시 (없으면 빈 자리)
  Widget _buildMark(AppLocalizations texts, _TileAnalysisState tileState) {
    return switch (tileState) {
      _TileAnalysisState.waiting => Icon(
        Icons.schedule_rounded,
        key: const ValueKey<String>('waiting'),
        size: BsSizes.iconSmall,
        color: BsColors.textPrimary,
        semanticLabel: texts.analysisStatusWaiting,
        shadows: const <Shadow>[
          Shadow(color: BsColors.handleOutline, blurRadius: BsSpacing.xs),
        ],
      ),
      _TileAnalysisState.notStarted => BsTileBadge(
        key: const ValueKey<String>('notStarted'),
        label: texts.libraryBadgeNotAnalyzed,
      ),
      _TileAnalysisState.paused => BsTileBadge(
        key: const ValueKey<String>('paused'),
        label: texts.libraryBadgePaused,
        icon: Icons.play_arrow_rounded,
      ),
      _TileAnalysisState.failed => BsTileBadge(
        key: const ValueKey<String>('failed'),
        label: texts.libraryBadgeFailed,
        icon: Icons.error_outline_rounded,
        isDanger: true,
      ),
      _TileAnalysisState.pendingFlights => BsTileBadge(
        key: const ValueKey<String>('pendingFlights'),
        label: texts.libraryBadgePendingFlights,
        hasAttentionDot: true,
      ),
      _TileAnalysisState.possibles => BsTileBadge(
        key: const ValueKey<String>('possibles'),
        label: texts.analysisStatusPossibleCount(
          shot.analysis?.possibleShotCount ?? 0,
        ),
        hasAttentionDot: true,
      ),
      _TileAnalysisState.notFound => BsTileBadge(
        key: const ValueKey<String>('notFound'),
        label: texts.analysisStatusNotFound,
        hasAttentionDot: true,
      ),
      _TileAnalysisState.analyzing || _TileAnalysisState.none =>
        const SizedBox.shrink(key: ValueKey<String>('none')),
    };
  }
}

/// 칸 분석 표시 상태
enum _TileAnalysisState {
  none,
  notStarted,
  waiting,
  analyzing,
  paused,
  failed,
  pendingFlights,
  possibles,
  notFound,
}
