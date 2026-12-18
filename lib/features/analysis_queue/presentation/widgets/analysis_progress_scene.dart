import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 실제 분석 진행량만 코스에 표시하고 미검출은 출발점에 유지
class AnalysisProgressScene extends StatefulWidget {
  const AnalysisProgressScene({
    super.key,
    required this.buildCourse,
    required this.progressFraction,
    required this.isDone,
    required this.hasFoundBall,
    required this.semanticLabel,
    this.isPaused = false,
  });

  final Widget Function(Animation<double>) buildCourse;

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

  double get _targetTimeline => widget.isDone
      ? (widget.hasFoundBall ? 1 : 0)
      : widget.progressFraction.clamp(0.0, 1.0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) _timeline.value = _targetTimeline;
  }

  @override
  void didUpdateWidget(AnalysisProgressScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPaused ||
        widget.isDone ||
        BsMotion.isReduced(context) ||
        _targetTimeline < _timeline.value) {
      _timeline.value = _targetTimeline;
    } else if (widget.progressFraction != oldWidget.progressFraction ||
        oldWidget.isPaused) {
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
              child: Semantics(
                label: widget.semanticLabel,
                image: true,
                child: widget.buildCourse(_timeline),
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
