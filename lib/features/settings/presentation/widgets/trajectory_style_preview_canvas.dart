import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// 지금 기본 스타일 (지정한 적 없으면 새 영상이 쓰는 첫 프리셋)
final defaultTrajectoryStyleProvider = Provider<TrajectoryStyle>(
  (Ref ref) =>
      ref.watch(shotLibraryProvider).value?.defaultStyle ??
      trajectoryPresets.first.style,
);

/// 기본 선 미리보기: 골프장 장면 그림 위에 편집 화면과 같은 그리기·굵기
class TrajectoryStylePreviewCanvas extends ConsumerWidget {
  const TrajectoryStylePreviewCanvas({super.key});

  // 가로 / 세로 (장면 그림과 같은 비율)
  static const double _aspectRatio = 16 / 9;
  // 선 영역의 폭 비율과 가로 위치(-1 왼쪽 ~ 1 오른쪽): 골퍼 앞에서 출발해 깃발에 착지
  static const double _lineWidthFactor = 0.79;
  static const double _lineAlignmentX = 0.75;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrajectoryStyle style = ref.watch(defaultTrajectoryStyleProvider);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BsRadius.inner),
        child: AspectRatio(
          aspectRatio: _aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const BsIllustration.fill(
                kind: BsIllustrationKind.trajectoryPreviewScene,
              ),
              FractionallySizedBox(
                alignment: const Alignment(_lineAlignmentX, 0),
                widthFactor: _lineWidthFactor,
                child: AnimatedSwitcher(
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
