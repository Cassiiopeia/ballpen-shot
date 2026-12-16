import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/intro/domain/intro_flight_path.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_scene.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 분석 장면: 소개와 같은 저녁 장면, 공이 선 위를 진행률만큼 날아가고 공을 찾고 끝나면 그린에 도착 (못 찾으면 티 위에서 조용히 끝)
/// 진행률이 바뀔 때만 한 번 움직이고 멈춤 (프레임마다 도는 반복 없음, 동작 줄이기면 바로 이동)
class AnalysisProgressScene extends StatefulWidget {
  const AnalysisProgressScene({
    super.key,
    required this.progressFraction,
    required this.isDone,
    required this.hasFoundBall,
    required this.semanticLabel,
    this.isPaused = false,
  });

  // 묶음 전체 진행률 0..1
  final double progressFraction;
  final bool isDone;
  // 끝난 묶음에서 공을 찾은 영상이 하나라도 있는지 (없으면 도착 장면 대신 조용한 끝)
  final bool hasFoundBall;
  final String semanticLabel;
  // 잠시 멈춤: 장면을 어둡게 눌러 두고 가운데에 멈춤 표시 (실패가 아니라 쉬는 모습)
  final bool isPaused;

  @override
  State<AnalysisProgressScene> createState() => _AnalysisProgressSceneState();
}

class _AnalysisProgressSceneState extends State<AnalysisProgressScene>
    with SingleTickerProviderStateMixin {
  late final AnimationController _timeline = AnimationController(
    vsync: this,
    duration: BsMotion.fill,
    value: _targetTimeline,
  );

  /// 진행률 > 시간선 값: 날아감 구간에서 공이 진행률 위치에 오게 함 (끝나면 그린 도착)
  double get _targetTimeline {
    if (widget.isDone) return widget.hasFoundBall ? 1 : 0;
    return IntroFlightPath.lookEnd +
        widget.progressFraction.clamp(0.0, 1.0) *
            (IntroFlightPath.flightEnd - IntroFlightPath.lookEnd);
  }

  @override
  void didUpdateWidget(AnalysisProgressScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (BsMotion.isReduced(context)) {
      _timeline.value = _targetTimeline;
    } else {
      _timeline.animateTo(_targetTimeline, curve: BsMotion.curve);
    }
  }

  @override
  void dispose() {
    _timeline.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Duration fadeDuration = BsMotion.resolve(context, BsMotion.normal);
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.card),
      child: SizedBox(
        height: BsSizes.analysisSceneHeight,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            AnimatedOpacity(
              opacity: widget.isPaused ? BsMotion.pausedSceneOpacity : 1,
              duration: fadeDuration,
              curve: BsMotion.curve,
              child: IntroScene(
                timeline: _timeline,
                semanticLabel: widget.semanticLabel,
              ),
            ),
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: widget.isPaused ? 1 : 0,
                duration: fadeDuration,
                curve: BsMotion.curve,
                child: const Center(child: _PausedBadge()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 멈춤 표시: 영상 위 조작부와 같은 반투명 검정 원 + 멈춤 아이콘
class _PausedBadge extends StatelessWidget {
  const _PausedBadge();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: BsColors.videoOverlayFill,
        shape: BoxShape.circle,
      ),
      child: SizedBox.square(
        dimension: BsSizes.buttonHeight,
        child: Icon(
          Icons.pause_rounded,
          size: BsSizes.icon,
          color: BsColors.textPrimary,
        ),
      ),
    );
  }
}
