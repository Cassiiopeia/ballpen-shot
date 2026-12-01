import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';

/// 궤적 층: 재생 시각 변화는 위젯 재빌드 없이 다시 그리기만
class EditorTrajectoryLayer extends ConsumerWidget {
  const EditorTrajectoryLayer({super.key, required this.position});

  final ValueListenable<Duration> position;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      TrajectoryCurve curve,
      TrajectoryStyle style,
      bool isFullPathVisible,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.curve, state.style, state.isFullPathVisible),
      ),
    );
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: TrajectoryPainter(
            curve: curve,
            style: style,
            readPosition: () => position.value,
            isFullPathVisible: isFullPathVisible,
            repaint: position,
          ),
        ),
      ),
    );
  }
}
