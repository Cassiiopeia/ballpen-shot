import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/presentation/widgets/save_scene_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_glow.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 완료 카드의 영상 장면: 그림과 영상 비율(가로 / 세로)
typedef ExportSavedFrame = ({Uint8List imageBytes, double aspectRatio});

/// 저장 중 > 완료가 이어지는 한 장면: 진행률이 공을 날리고, 끝나면 착지 자리에서 영상 카드가 솟음
/// 동작 줄이기: 진행률 자리 그대로의 정지 그림
class ExportSaveScene extends StatelessWidget {
  const ExportSaveScene({
    super.key,
    required this.progress,
    required this.lineColor,
    this.isCompleted = false,
    this.isFlightShown = true,
    this.savedFrame,
  });

  final double progress;
  final Color lineColor;
  final bool isCompleted;
  // 실패·취소: 코스만
  final bool isFlightShown;
  // 완료 카드의 영상 장면 (null: 카드 없음)
  final ExportSavedFrame? savedFrame;

  // 끝나기 전에 공이 갈 수 있는 곳 (깃발 착지는 완료가 되어야)
  static const double _maximumUnfinishedFlight = 0.96;

  @override
  Widget build(BuildContext context) {
    final ExportSavedFrame? savedFrame = this.savedFrame;
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.card),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxHeight: BsSizes.saveSceneMaxHeight,
        ),
        child: AspectRatio(
          aspectRatio:
              SaveScenePainter.designWidth / SaveScenePainter.designHeight,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              RepaintBoundary(child: _buildScene(context)),
              if (isCompleted && savedFrame != null)
                _SavedVideoCard(frame: savedFrame),
            ],
          ),
        ),
      ),
    );
  }

  /// 진행률을 따라가는 비행, 완료면 착지 물결 한 번
  Widget _buildScene(BuildContext context) {
    final Duration follow = BsMotion.resolve(context, BsMotion.fill);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(
        end: isCompleted ? 1 : progress.clamp(0, _maximumUnfinishedFlight),
      ),
      duration: follow,
      curve: BsMotion.curve,
      builder: (BuildContext context, double flight, Widget? child) =>
          TweenAnimationBuilder<double>(
            tween: Tween<double>(end: isCompleted ? 1 : 0),
            duration: BsMotion.resolve(context, BsMotion.savedCardRise),
            builder: (BuildContext context, double landing, Widget? child) =>
                CustomPaint(
                  painter: SaveScenePainter(
                    flight: flight,
                    landing: landing,
                    lineColor: lineColor,
                    isFlightShown: isFlightShown,
                  ),
                ),
          ),
    );
  }
}

/// 완료 주인공: 저장한 영상 장면 카드(영상 비율 그대로), 깃발 자리에서 눕던 것이 일어서며 가운데로
class _SavedVideoCard extends StatelessWidget {
  const _SavedVideoCard({required this.frame});

  final ExportSavedFrame frame;

  // 누운 각도(라디안)와 시작 크기
  static const double _startTilt = 1.1;
  static const double _startScale = 0.05;
  // 장면 대비 카드가 차지하는 최대 비율 (세로·가로·정사각 영상이 잘리지 않고 안에 들어감)
  static const double _maximumSizeFactor = 0.88;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: BsMotion.resolve(context, BsMotion.savedCardRise),
      curve: BsMotion.curve,
      builder: (BuildContext context, double rise, Widget? card) => Align(
        alignment: Alignment.lerp(
          const Alignment(0.3, 0.4),
          Alignment.center,
          rise,
        )!,
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateX(_startTilt * (1 - rise))
            ..scaleByDouble(
              _startScale + (1 - _startScale) * rise,
              _startScale + (1 - _startScale) * rise,
              1,
              1,
            ),
          child: card,
        ),
      ),
      child: FractionallySizedBox(
        widthFactor: _maximumSizeFactor,
        heightFactor: _maximumSizeFactor,
        child: Center(
          child: AspectRatio(
            aspectRatio: frame.aspectRatio,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(BsRadius.card)),
                boxShadow: BsGlow.savedCard,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(BsRadius.card),
                child: Image.memory(
                  frame.imageBytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
