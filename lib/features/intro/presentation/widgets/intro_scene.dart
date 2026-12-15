import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/intro/domain/intro_flight_path.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_scene_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 소개 장면: 배경 > 앱의 실제 궤적 선(TrajectoryPainter, 기본 투어 스타일) > 공 캐릭터 > 거리 라벨
/// 시간선 0..1 한 값으로 구동: 살펴봄 > 날아감 > 그린에 멈춤 (선은 그대로 남음), 프레임마다 위젯을 다시 만들지 않음
class IntroScene extends StatelessWidget {
  const IntroScene({
    super.key,
    required this.timeline,
    required this.semanticLabel,
    this.distanceLabel,
  });

  // 공 캐릭터 한 변 (장면 폭 비율): 티 위 큰 모습, 날아가는 중 시작과 끝
  static const double _heroBallWidthRatio = 0.3;
  // 낮은 장면에서 돋보기 공이 아래로 잘리지 않는 높이 비율 (티 위치 세로 0.8 기준 아래 여백 포함)
  static const double _heroBallMaxHeightRatio = 0.36;
  static const double _flyingBallWidthRatio = 0.13;
  static const double _landedBallWidthRatio = 0.07;
  // 멈춘 뒤 공 크기 (착지 크기의 1.5배, 눈이 읽힘)
  static const double _restingBallWidthRatio = 0.105;

  // 소개 선 스타일: 앱의 기본 프리셋(투어)을 그대로 씀
  static final TrajectoryStyle _trajectoryStyle = trajectoryPresets.first.style;

  final Animation<double> timeline;
  final String semanticLabel;
  // 그린 옆 거리 라벨 (null이면 숨김), 답을 고르면 바로 바뀜
  final String? distanceLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      image: true,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                CustomPaint(painter: IntroScenePainter(timeline: timeline)),
                AnimatedBuilder(
                  animation: timeline,
                  builder: (BuildContext context, Widget? child) =>
                      IntroFlightPath.flightProgressAt(timeline.value) <= 0
                      ? const SizedBox.shrink()
                      : child!,
                  child: CustomPaint(
                    painter: TrajectoryPainter(
                      curve: IntroFlightPath.curve,
                      style: _trajectoryStyle,
                      readPosition: () => IntroFlightPath.timeAt(
                        IntroFlightPath.flightProgressAt(timeline.value),
                      ),
                      isFullPathVisible: false,
                      repaint: timeline,
                    ),
                  ),
                ),
                LayoutBuilder(builder: _buildCharacterLayer),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCharacterLayer(
    BuildContext context,
    BoxConstraints constraints,
  ) {
    final Size size = constraints.biggest;
    return AnimatedBuilder(
      animation: timeline,
      builder: (BuildContext context, Widget? child) {
        final double timelineProgress = timeline.value;
        final double flight = IntroFlightPath.flightProgressAt(
          timelineProgress,
        );
        // 착지 뒤에는 한 번 튀고 굴러 멈춤
        final Offset normalized =
            (IntroFlightPath.curve.positionAt(IntroFlightPath.timeAt(flight)) ??
                IntroFlightPath.teePosition) +
            IntroFlightPath.settleOffsetAt(timelineProgress);
        final bool isLooking = timelineProgress < IntroFlightPath.lookEnd;
        final bool isLanded = timelineProgress >= IntroFlightPath.flightEnd;
        final BsIllustrationKind kind = isLooking
            ? BsIllustrationKind.analysisSearching
            : isLanded
            ? BsIllustrationKind.taskSucceeded
            : BsIllustrationKind.homeFlight;
        final double widthRatio = isLooking
            ? _heroBallWidthRatio
            : isLanded
            ? _landedBallWidthRatio +
                  (_restingBallWidthRatio - _landedBallWidthRatio) *
                      IntroFlightPath.settleProgressAt(timelineProgress)
            : _flyingBallWidthRatio +
                  (_landedBallWidthRatio - _flyingBallWidthRatio) * flight;
        final double ballSize = isLooking
            ? math.min(
                size.width * widthRatio,
                size.height * _heroBallMaxHeightRatio,
              )
            : size.width * widthRatio;
        return Stack(
          children: <Widget>[
            Positioned(
              left: normalized.dx * size.width - ballSize / 2,
              top: normalized.dy * size.height - ballSize / 2,
              child: BsIllustration(kind: kind, size: ballSize),
            ),
            if (distanceLabel != null && isLanded)
              _buildDistanceLabel(
                size,
                math.min(1, (timelineProgress - IntroFlightPath.flightEnd) * 6),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDistanceLabel(Size size, double opacity) {
    return Positioned(
      left: IntroFlightPath.landingPosition.dx * size.width - size.width * 0.1,
      top: IntroFlightPath.landingPosition.dy * size.height + BsSpacing.md,
      child: Opacity(
        opacity: opacity,
        child: Text(
          distanceLabel!,
          style: BsTypography.label.copyWith(color: BsColors.textPrimary),
        ),
      ),
    );
  }
}
