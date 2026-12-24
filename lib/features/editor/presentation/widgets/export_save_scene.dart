import 'dart:io';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/presentation/widgets/save_scene_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_scene_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 저장 중 > 완료가 이어지는 한 장면: 진행률이 공을 날리고, 끝나면 착지 자리에서 영상 카드가 솟음
/// 동작 줄이기: 진행률 자리 그대로의 정지 그림
class ExportSaveScene extends StatelessWidget {
  const ExportSaveScene({
    super.key,
    required this.progress,
    required this.lineColor,
    this.isCompleted = false,
    this.isFlightShown = true,
    this.thumbnailFilePath,
  });

  final double progress;
  final Color lineColor;
  final bool isCompleted;
  // 실패·취소: 코스만
  final bool isFlightShown;
  // 완료 카드의 영상 장면 (null: 카드 없음)
  final String? thumbnailFilePath;

  @override
  Widget build(BuildContext context) {
    final String? thumbnailFilePath = this.thumbnailFilePath;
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
              if (isCompleted && thumbnailFilePath != null)
                _SavedVideoCard(filePath: thumbnailFilePath),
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
      tween: Tween<double>(end: isCompleted ? 1 : progress.clamp(0, 1)),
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

/// 완료 주인공: 저장한 영상 장면 카드, 깃발 자리에서 눕던 것이 일어서며 가운데로
class _SavedVideoCard extends StatelessWidget {
  const _SavedVideoCard({required this.filePath});

  final String filePath;

  // 누운 각도(라디안)와 시작 크기
  static const double _startTilt = 1.1;
  static const double _startScale = 0.05;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: BsMotion.resolve(context, BsMotion.savedCardRise),
      curve: BsMotion.curve,
      builder: (BuildContext context, double rise, Widget? card) => Align(
        alignment: Alignment.lerp(
          const Alignment(0.3, 0.4),
          const Alignment(0, -0.45),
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
        widthFactor: 0.78,
        heightFactor: 0.56,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(BsRadius.card)),
            boxShadow: <BoxShadow>[
              BoxShadow(color: BsSceneColors.shadow, blurRadius: 24),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(BsRadius.card),
            child: Image.file(
              File(filePath),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? stack) =>
                      const SizedBox.shrink(),
            ),
          ),
        ),
      ),
    );
  }
}
