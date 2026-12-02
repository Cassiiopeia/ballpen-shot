import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';

/// 궤적 층: 타구마다 곡선을 따로 그림 (각자 자기 구간의 영상 시각에 맞춰 나타남, 스타일은 공유)
/// 재생 시각과 재생 여부 변화는 위젯 재빌드 없이 다시 그리기만
class EditorTrajectoryLayer extends ConsumerWidget {
  const EditorTrajectoryLayer({
    super.key,
    required this.position,
    required this.isPlaying,
  });

  final ValueListenable<Duration> position;
  final ValueListenable<bool> isPlaying;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      List<BallFlight> flights,
      TrajectoryStyle style,
      bool isFullPathVisible,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.flights, state.style, state.isFullPathVisible),
      ),
    );
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            for (final BallFlight flight in flights)
              if (flight.points.isNotEmpty)
                CustomPaint(
                  painter: TrajectoryPainter(
                    curve: flight.curve,
                    style: style,
                    readPosition: () => position.value,
                    isFullPathVisible: isFullPathVisible,
                    readIsPlaying: () => isPlaying.value,
                    repaint: Listenable.merge(<Listenable>[
                      position,
                      isPlaying,
                    ]),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
