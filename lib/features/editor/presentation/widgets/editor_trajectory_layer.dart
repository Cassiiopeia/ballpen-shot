import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_draw_clock.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_overrun.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_opacity.dart';

/// 궤적 층: 타구마다 곡선을 따로 그림 (각자 자기 구간의 영상 시각에 맞춰 나타남, 스타일은 공유)
/// 타구를 선택하면 선택하지 않은 타구는 흐리게 (선택 없으면 모두 그대로)
/// 재생 시각과 재생 여부 변화는 위젯 재빌드 없이 다시 그리기만
/// 영상 끝을 넘는 궤적은 끝 프레임에 멈춘 채 마저 그림 (TrajectoryDrawClock)
class EditorTrajectoryLayer extends ConsumerStatefulWidget {
  const EditorTrajectoryLayer({
    super.key,
    required this.position,
    required this.isPlaying,
    required this.videoDuration,
  });

  final ValueListenable<Duration> position;
  final ValueListenable<bool> isPlaying;
  final Duration videoDuration;

  @override
  ConsumerState<EditorTrajectoryLayer> createState() =>
      _EditorTrajectoryLayerState();
}

class _EditorTrajectoryLayerState extends ConsumerState<EditorTrajectoryLayer>
    with SingleTickerProviderStateMixin {
  late TrajectoryDrawClock _drawClock = _createDrawClock();

  TrajectoryDrawClock _createDrawClock() => TrajectoryDrawClock(
    position: widget.position,
    isPlaying: widget.isPlaying,
    tickerProvider: this,
  );

  @override
  void didUpdateWidget(EditorTrajectoryLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.position, widget.position) &&
        identical(oldWidget.isPlaying, widget.isPlaying)) {
      return;
    }
    _drawClock.dispose();
    _drawClock = _createDrawClock();
  }

  @override
  void dispose() {
    _drawClock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (
      List<BallFlight> flights,
      TrajectoryStyle style,
      bool isFullPathVisible,
      int? selectedFlightIndex,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) => (
          state.flights,
          state.style,
          state.isFullPathVisible,
          state.selectedFlightIndex,
        ),
      ),
    );
    _drawClock.updateOverrun(
      TrajectoryOverrun.measure(
        flights: flights,
        videoDuration: widget.videoDuration,
      ),
    );
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            for (final (int flightIndex, BallFlight flight) in flights.indexed)
              if (flight.points.isNotEmpty)
                AnimatedOpacity(
                  opacity:
                      selectedFlightIndex == null ||
                          selectedFlightIndex == flightIndex
                      ? 1
                      : BsOpacity.dimmedFlight,
                  duration: BsMotion.resolve(context, BsMotion.fast),
                  child: CustomPaint(
                    painter: TrajectoryPainter(
                      curve: flight.curve,
                      cameraMotion: flight.cameraMotion,
                      style: style,
                      readPosition: () => _drawClock.value,
                      isFullPathVisible: isFullPathVisible,
                      readIsPlaying: () =>
                          widget.isPlaying.value || _drawClock.isTailRunning,
                      repaint: Listenable.merge(<Listenable>[
                        _drawClock,
                        widget.isPlaying,
                      ]),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
