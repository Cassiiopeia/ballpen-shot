import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/intro/domain/intro_flight_path.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_scene.dart';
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
  });

  // 묶음 전체 진행률 0..1
  final double progressFraction;
  final bool isDone;
  // 끝난 묶음에서 공을 찾은 영상이 하나라도 있는지 (없으면 도착 장면 대신 조용한 끝)
  final bool hasFoundBall;
  final String semanticLabel;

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
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.card),
      child: SizedBox(
        height: BsSizes.analysisSceneHeight,
        child: IntroScene(
          timeline: _timeline,
          semanticLabel: widget.semanticLabel,
        ),
      ),
    );
  }
}
