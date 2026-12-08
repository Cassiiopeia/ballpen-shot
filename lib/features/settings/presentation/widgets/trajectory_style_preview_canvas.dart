import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// 지금 기본 스타일 (지정한 적 없으면 새 영상이 쓰는 첫 프리셋)
final defaultTrajectoryStyleProvider = Provider<TrajectoryStyle>(
  (Ref ref) =>
      ref.watch(shotLibraryProvider).value?.defaultStyle ??
      trajectoryPresets.first.style,
);

/// 기본 선 미리보기: 최근 샷 장면(없으면 빈 바탕) 위에 편집 화면과 같은 그리기·굵기
class TrajectoryStylePreviewCanvas extends ConsumerWidget {
  const TrajectoryStylePreviewCanvas({super.key});

  // 가로 / 세로
  static const double _aspectRatio = 16 / 9;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrajectoryStyle style = ref.watch(defaultTrajectoryStyleProvider);
    final ShotLibraryState? library = ref.watch(shotLibraryProvider).value;
    final String? thumbnailFilePath = library?.resolveFilePath(
      library.shots
          .where((Shot shot) => shot.thumbnailRelativePath != null)
          .firstOrNull
          ?.thumbnailRelativePath,
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BsRadius.inner),
        child: AspectRatio(
          aspectRatio: _aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const ColoredBox(color: BsColors.surface),
              if (thumbnailFilePath != null) ...<Widget>[
                Image.file(
                  File(thumbnailFilePath),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
                // 밝은 장면에서도 선이 읽히게 살짝 어둡게
                const ColoredBox(color: BsColors.waitingTileDim),
              ],
              AnimatedSwitcher(
                duration: BsMotion.resolve(context, BsMotion.normal),
                child: SizedBox.expand(
                  key: ValueKey<TrajectoryStyle>(style),
                  child: CustomPaint(
                    painter: TrajectoryPainter.preview(
                      style: style,
                      isVideoScale: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
