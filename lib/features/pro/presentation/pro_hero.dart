import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// PRO 로 만드는 결과 미리보기: 코스 장면 + 이어 저장한 타구 선 2개 + 모서리의 내 로고
class ProHero extends StatelessWidget {
  const ProHero({super.key});

  static const String logoSample = '내 로고';
  static const String joinSample = '타구 1 + 2';

  // 둘째 타구: 같은 출발점에서 더 낮게 (선 영역 높이 배율, 출발점 위치 비율)
  static const double _secondShotHeightScale = 0.62;
  static const FractionalOffset _teeOffset = FractionalOffset(0, 0.9);

  @override
  Widget build(BuildContext context) {
    final TrajectoryStyle first = TrajectoryStyle.fallback.copyWith(
      color: BsColors.trajectoryPalette.first,
    );
    final TrajectoryStyle second = TrajectoryStyle.fallback.copyWith(
      color: BsColors.trajectoryPalette[2],
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BsRadius.inner),
        child: AspectRatio(
          aspectRatio: TrajectoryCourse.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              TrajectoryCourse(style: first),
              // 코스 그림의 선 영역과 같은 자리
              FractionallySizedBox(
                alignment: const Alignment(TrajectoryCourse.lineAlignmentX, 0),
                widthFactor: TrajectoryCourse.lineWidthFactor,
                child: Transform.scale(
                  scaleY: _secondShotHeightScale,
                  alignment: _teeOffset,
                  child: CustomPaint(
                    painter: TrajectoryPainter.preview(
                      style: second,
                      isVideoScale: true,
                    ),
                  ),
                ),
              ),
              const Positioned(
                top: BsSpacing.md,
                right: BsSpacing.md,
                child: _Badge(logoSample, isLogo: true),
              ),
              const Positioned(
                bottom: BsSpacing.sm,
                right: BsSpacing.md,
                child: _Badge(joinSample),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.isLogo = false});

  final String text;
  final bool isLogo;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isLogo ? BsColors.accent : BsColors.videoOverlayFill,
        borderRadius: BorderRadius.circular(BsRadius.sm),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: BsSpacing.sm,
          vertical: BsSpacing.xs,
        ),
        child: Text(
          text,
          // 그림 위 표시: 글자 크기 설정과 무관하게 장면 비율 유지
          textScaler: TextScaler.noScaling,
          style: BsTypography.caption.copyWith(
            color: isLogo ? BsColors.onAccent : BsColors.textPrimary,
          ),
        ),
      ),
    );
  }
}
