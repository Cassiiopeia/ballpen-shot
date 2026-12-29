import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_preview.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_scorecard_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_number_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_marker_painter.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_number_painter.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_painter.dart';
import 'package:ballpen_shot/features/shot_overlay/presentation/shot_scorecard_placement.dart';
import 'package:ballpen_shot/features/trajectory/presentation/locked_style_preview_provider.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_opacity.dart';

/// 궤적 층: 타구마다 곡선을 각자의 영상 시각에 그림, 선택 안 한 타구는 흐리게
/// 재생 중에는 재빌드 없이 다시 그리기만, 영상 끝 뒤 남은 궤적·스타일 변경은 한 번 마저·다시 그려 보임
class EditorTrajectoryLayer extends ConsumerStatefulWidget {
  const EditorTrajectoryLayer({
    super.key,
    required this.position,
    required this.isPlaying,
    required this.videoDuration,
    required this.isPointDragging,
    required this.readIsShowingCompleteLine,
  });

  // 점 끄는 중: 착지 자리 원을 숨겨 손가락 밑을 비움
  final ValueListenable<bool> isPointDragging;
  final ValueListenable<Duration> position;
  final ValueListenable<bool> isPlaying;
  final Duration videoDuration;

  // 완성 선 장면으로 가는 탐색인지 (그리기 연출을 끄지 않음)
  final bool Function() readIsShowingCompleteLine;

  @override
  ConsumerState<EditorTrajectoryLayer> createState() =>
      _EditorTrajectoryLayerState();
}

class _EditorTrajectoryLayerState extends ConsumerState<EditorTrajectoryLayer>
    with TickerProviderStateMixin {
  late final TrajectoryStylePreview _stylePreview = TrajectoryStylePreview(
    tickerProvider: this,
  );

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_onPositionChanged);
    widget.isPlaying.addListener(_stopStylePreview);
  }

  void _stopStylePreview() => _stylePreview.stop();

  /// 사용자가 다른 시각으로 옮기면 연출 중단, 결과 적용 직후의 완성 선 탐색은 제외
  void _onPositionChanged() {
    if (!widget.readIsShowingCompleteLine()) _stopStylePreview();
  }

  /// 멈춘 편집 중(움직임 미리보기 제외): 선택한 타구는 스타일 선을 끝까지 그려 프리셋·색상 변경이 바로 보임 (#389)
  bool get _isEditPreviewShown =>
      !widget.isPlaying.value && !_stylePreview.isRunning;

  /// 움직임 스타일이 바뀜: 정지 중이면 미리보기
  void _onStyleChanged(TrajectoryStyle? previous, TrajectoryStyle next) {
    if (previous == null ||
        widget.isPlaying.value ||
        !TrajectoryStylePreview.hasMotionStyleChanged(previous, next)) {
      return;
    }
    _stylePreview.start(ref.read(editorProvider).flights, next);
  }

  /// 선이 처음 생김(분석 결과 적용): 정지 중이면 출발부터 한 번 그려 보임
  void _onFlightsChanged(List<BallFlight>? previous, List<BallFlight> next) {
    final bool isFirstLine =
        (previous?.every((BallFlight flight) => flight.points.isEmpty) ??
            false) &&
        next.any((BallFlight flight) => flight.points.length > 1);
    if (!isFirstLine || widget.isPlaying.value || BsMotion.isReduced(context)) {
      return;
    }
    _stylePreview.start(next, ref.read(editorProvider).style);
  }

  @override
  void didUpdateWidget(EditorTrajectoryLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.position, widget.position) &&
        identical(oldWidget.isPlaying, widget.isPlaying)) {
      return;
    }
    oldWidget.position.removeListener(_onPositionChanged);
    oldWidget.isPlaying.removeListener(_stopStylePreview);
    widget.position.addListener(_onPositionChanged);
    widget.isPlaying.addListener(_stopStylePreview);
  }

  @override
  void dispose() {
    widget.position.removeListener(_onPositionChanged);
    widget.isPlaying.removeListener(_stopStylePreview);
    _stylePreview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TrajectoryStyle>(
      editorProvider.select((EditorState state) => state.style),
      _onStyleChanged,
    );
    ref.listen<List<BallFlight>>(
      editorProvider.select((EditorState state) => state.flights),
      _onFlightsChanged,
    );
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
    // 잠긴 선 미리 보기: 화면에만 그 선을 전체 경로로
    final TrajectoryStyle? lockedPreview = ref.watch(
      lockedStylePreviewProvider,
    );
    final TrajectoryStyle drawnStyle = lockedPreview ?? style;
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildMarkerLayer(flights),
            for (final (int flightIndex, BallFlight flight) in flights.indexed)
              if (flight.points.isNotEmpty)
                AnimatedOpacity(
                  opacity:
                      selectedFlightIndex == null ||
                          selectedFlightIndex == flightIndex
                      ? 1
                      : BsOpacity.dimmedFlight,
                  duration: BsMotion.resolve(context, BsMotion.fast),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: widget.isPointDragging,
                    builder: (BuildContext context, bool isDragging, _) =>
                        ListenableBuilder(
                          listenable: Listenable.merge(<Listenable>[
                            widget.isPlaying,
                            _stylePreview,
                          ]),
                          builder: (BuildContext context, Widget? _) =>
                              _buildFlightPaint(
                                flight,
                                drawnStyle,
                                isFullPathVisible:
                                    isFullPathVisible ||
                                    lockedPreview != null ||
                                    (selectedFlightIndex == flightIndex &&
                                        _isEditPreviewShown),
                                isLandingHidden: isDragging,
                              ),
                        ),
                  ),
                ),
            _buildNumberLayer(flights),
            _buildScorecardLayer(flights),
          ],
        ),
      ),
    );
  }

  Widget _buildFlightPaint(
    BallFlight flight,
    TrajectoryStyle style, {
    required bool isFullPathVisible,
    required bool isLandingHidden,
  }) {
    return CustomPaint(
      painter: TrajectoryPainter.flight(
        flight: flight,
        isLandingHidden: isLandingHidden,
        style: style,
        readPosition: () =>
            _stylePreview.drawTimeOf(flight, widget.position.value),
        isFullPathVisible: isFullPathVisible,
        readIsPlaying: () => widget.isPlaying.value || _stylePreview.isRunning,
        repaint: Listenable.merge(<Listenable>[
          widget.position,
          widget.isPlaying,
          _stylePreview,
        ]),
      ),
    );
  }

  /// 수치 층: 궤적 위, 영상 저장과 같은 ShotNumberPainter, 보여 줄 값이 없으면 빈 칸
  Widget _buildNumberLayer(List<BallFlight> flights) {
    final (
      ShotNumberSettings numbers,
      ShotMarkerSettings markers,
      bool isMirrored,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.overlay.numbers, state.overlay.markers, state.isMirrored),
      ),
    );
    final List<ShotNumberWindow> windows = ShotNumberWindow.windowsOf(
      flights,
      numbers,
      isCountingEnabled: !BsMotion.isReduced(context),
    );
    if (windows.isEmpty) return const SizedBox.shrink();
    final DistanceUnit distanceUnit = ref.watch(distanceUnitProvider);
    return _buildInFrame(
      (Rect visibleArea) => ShotNumberPainter(
        flights: flights,
        windows: windows,
        markers: markers,
        readPosition: () => widget.position.value,
        isMirrored: isMirrored,
        distanceUnit: distanceUnit,
        visibleArea: visibleArea,
        repaint: widget.position,
      ),
    );
  }

  /// 스코어 표시 층: 맨 위, 영상 저장과 같은 ShotScorecardPainter, 칸이 비면 빈 칸
  Widget _buildScorecardLayer(List<BallFlight> flights) {
    final (ShotOverlay overlay, bool isMirrored) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.overlay, state.isMirrored),
      ),
    );
    final ShotScorecard scorecard = overlay.scorecard;
    if (!scorecard.hasContent) return const SizedBox.shrink();
    final DistanceUnit distanceUnit = ref.watch(distanceUnitProvider);
    final bool isFadeEnabled = !BsMotion.isReduced(context);
    return _buildInFrame(
      (Rect visibleArea) => ShotScorecardPainter(
        visibleArea: visibleArea,
        scorecard: scorecard,
        window: ShotScorecardWindow.of(scorecard, isFadeEnabled: isFadeEnabled),
        readPosition: () => widget.position.value,
        isMirrored: isMirrored,
        avoidedAreas: ShotScorecardAvoidedAreas(
          flights: flights,
          numberWindows: ShotNumberWindow.windowsOf(flights, overlay.numbers),
          markers: overlay.markers,
          distanceUnit: distanceUnit,
        ),
        repaint: widget.position,
      ),
    );
  }

  /// 화면에 고정되는 판은 저장에 남는 영역 안에 놓음
  Widget _buildInFrame(CustomPainter Function(Rect visibleArea) painterFor) {
    ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.clipEdit, state.flights, state.isMirrored),
      ),
    );
    final EditorState editorState = ref.read(editorProvider);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) =>
          CustomPaint(
            size: constraints.biggest,
            painter: painterFor(
              editorState.frameFor(constraints.biggest.aspectRatio).area,
            ),
          ),
    );
  }

  /// 표식 층: 궤적 아래 (선이 표식을 지나가도록), 영상 저장과 같은 ShotMarkerPainter, 꺼져 있으면 빈 칸
  Widget _buildMarkerLayer(List<BallFlight> flights) {
    final (ShotMarkerSettings markers, bool isMirrored) = ref.watch(
      editorProvider.select(
        (EditorState state) => (state.overlay.markers, state.isMirrored),
      ),
    );
    if (!markers.hasVisibleMarker) return const SizedBox.shrink();
    return CustomPaint(
      painter: ShotMarkerPainter(
        flights: flights,
        markers: markers,
        windows: ShotMarkerWindow.windowsOf(flights),
        readPosition: () => widget.position.value,
        isMirrored: isMirrored,
        distanceUnit: ref.watch(distanceUnitProvider),
        repaint: widget.position,
      ),
    );
  }
}
