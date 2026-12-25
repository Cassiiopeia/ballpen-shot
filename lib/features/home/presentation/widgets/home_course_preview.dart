import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// 시작 화면 그림: 골프장 장면 위에 고른 선 모양의 결과 선, 처음 한 번 출발부터 그려짐 (#660)
/// 동작 줄이기: 멈춘 그림
class HomeCoursePreview extends ConsumerStatefulWidget {
  const HomeCoursePreview({super.key});

  @override
  ConsumerState<HomeCoursePreview> createState() => _HomeCoursePreviewState();
}

class _HomeCoursePreviewState extends ConsumerState<HomeCoursePreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drawController = AnimationController(
    vsync: this,
    duration: BsMotion.flightReveal,
  );
  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    if (BsMotion.isReduced(context)) {
      _drawController.value = 1;
    } else {
      _drawController.forward();
    }
  }

  @override
  void dispose() {
    _drawController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(newVideoStyleProvider);
    // 멈출 때의 위치까지 그려야 끝나는 순간 선이 튀지 않음
    final double restProgress = TrajectoryPainter.previewRestProgressOf(style);
    return ExcludeSemantics(
      // 그림 판 1px 선: 그림 위에 덧그려 크기는 그대로
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: BsColors.line),
          borderRadius: BorderRadius.circular(BsRadius.inner),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(BsRadius.inner),
          child: AspectRatio(
            aspectRatio: TrajectoryCourse.aspectRatio,
            child: AnimatedBuilder(
              animation: _drawController,
              builder: (BuildContext context, Widget? _) => TrajectoryCourse(
                style: style,
                progress: _drawController.isCompleted
                    ? null
                    : AlwaysStoppedAnimation<double>(
                        BsMotion.curve.transform(_drawController.value) *
                            restProgress,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
