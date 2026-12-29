import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_backdrop.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_layout.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_light.dart';
import 'package:ballpen_shot/features/library/domain/shot_thumbnail_frame.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 저장 장면: 저장하는 영상의 한 장 위에 실제 궤적이 진행률만큼 그려짐
/// 받은 장면 한 장 > 영상 자리 맞추기(자르지 않음, 남는 곳은 장면 색 바탕) > 어둠 > 선
/// 완료 장면의 움직임(선 그리기 > 선마다 빛)이 끝나기까지
Duration exportStageSettleDurationOf(VideoExportRequest request) =>
    BsMotion.fill +
    BsMotion.exportLightPerLine * _drawableFlightsOf(request).length;

class ExportStageScene extends StatefulWidget {
  const ExportStageScene({
    super.key,
    required this.request,
    required this.frameBytes,
    required this.progress,
    required this.isCompleted,
    required this.isFailed,
  });

  final VideoExportRequest request;
  // 장면 한 장 (null: 못 읽음, 검은 바탕에 선만)
  final Uint8List? frameBytes;
  // 0..1 실제 내보내기 진행률
  final double progress;
  final bool isCompleted;
  final bool isFailed;

  @override
  State<ExportStageScene> createState() => _ExportStageSceneState();
}

class _ExportStageSceneState extends State<ExportStageScene>
    with SingleTickerProviderStateMixin {
  // 어둠의 짙기: 만드는 중, 완료, 실패
  static const double _runningShade = 0.34;
  static const double _completedShade = 0.08;
  static const double _failedShade = 0.68;
  static const double _failedLineOpacity = 0.45;
  // 위아래가 남는 영상의 세로 자리 (-1 위 끝, 0 가운데)
  static const double _letterboxedAlignmentY = -0.22;

  late final AnimationController _drawn = AnimationController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _followProgress();
  }

  @override
  void didUpdateWidget(ExportStageScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    _followProgress();
  }

  @override
  void dispose() {
    _drawn.dispose();
    super.dispose();
  }

  void _followProgress() {
    final double target = widget.isCompleted ? 1 : widget.progress.clamp(0, 1);
    if (BsMotion.isReduced(context)) {
      _drawn.value = target;
      return;
    }
    unawaited(
      _drawn.animateTo(target, duration: BsMotion.fill, curve: BsMotion.curve),
    );
  }

  List<BallFlight> get _flights => _drawableFlightsOf(widget.request);

  @override
  Widget build(BuildContext context) {
    final double aspectRatio = widget.request.videoAspectRatio;
    if (exportStageLayout == ExportStageLayout.card) {
      return Center(
        child: AspectRatio(
          aspectRatio: aspectRatio,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(BsRadius.card),
            child: _buildVideo(context),
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size screen = constraints.biggest;
        final Size video = _toVideoSize(screen, aspectRatio);
        final bool isLetterboxed = video.height < screen.height;
        // 위아래가 남는 영상은 눈높이(가운데보다 위)에
        final double alignmentY = isLetterboxed ? _letterboxedAlignmentY : 0;
        final double videoTop =
            (screen.height - video.height) / 2 * (1 + alignmentY);
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ExportStageBackdrop(
              frameBytes: widget.frameBytes,
              videoTopFraction: videoTop / screen.height,
              videoBottomFraction: (videoTop + video.height) / screen.height,
            ),
            // 가로 영상은 화면보다 낮고, 꽉 채운 세로 영상은 화면보다 넓음
            OverflowBox(
              alignment: Alignment(0, alignmentY),
              minWidth: video.width,
              maxWidth: video.width,
              minHeight: video.height,
              maxHeight: video.height,
              child: _buildVideo(context, isEdgeFaded: isLetterboxed),
            ),
          ],
        );
      },
    );
  }

  /// 세로 영상이고 선이 잘리지 않으면 화면을 꽉 채움, 아니면 전체가 보이게 맞춤
  Size _toVideoSize(Size screen, double aspectRatio) {
    final Size contained = screen.aspectRatio > aspectRatio
        ? Size(screen.height * aspectRatio, screen.height)
        : Size(screen.width, screen.width / aspectRatio);
    if (aspectRatio >= 1 || screen.aspectRatio > aspectRatio) return contained;
    final Size covered = Size(screen.height * aspectRatio, screen.height);
    // 양옆에서 잘려 나가는 비율 (한쪽)
    final double hidden = (1 - screen.width / covered.width) / 2;
    final bool isLineKept = _flights.every(
      (BallFlight flight) => flight.curve.samples.every(
        (Offset sample) => sample.dx >= hidden && sample.dx <= 1 - hidden,
      ),
    );
    return isLineKept ? covered : contained;
  }

  /// 영상 자리: 장면 > 어둠 > 선 (좌우 반전 저장이면 장면과 선을 함께 뒤집음)
  Widget _buildVideo(BuildContext context, {bool isEdgeFaded = false}) {
    final Uint8List? bytes = widget.frameBytes;
    final Duration duration = BsMotion.resolve(context, BsMotion.exportReveal);
    final double shade = widget.isFailed
        ? _failedShade
        : widget.isCompleted
        ? _completedShade
        : _runningShade;
    final Widget picture = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (bytes != null)
          Transform.flip(
            flipX: widget.request.isMirrored,
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
          ),
        AnimatedContainer(
          duration: duration,
          color: BsColors.background.withValues(alpha: shade),
        ),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (isEdgeFaded)
          _fadeVerticalEdges(picture)
        else ...<Widget>[const ColoredBox(color: BsColors.background), picture],
        Transform.flip(
          flipX: widget.request.isMirrored,
          child: AnimatedOpacity(
            duration: duration,
            opacity: widget.isFailed ? _failedLineOpacity : 1,
            child: RepaintBoundary(child: _buildLines()),
          ),
        ),
        // 저장이 끝나면 선을 따라 빛 한 번 (선 없이 저장하면 없음)
        if (widget.isCompleted && _flights.isNotEmpty)
          Transform.flip(
            flipX: widget.request.isMirrored,
            child: RepaintBoundary(
              child: ExportStageLight(
                flights: _flights,
                style: widget.request.style,
                sceneTime: toExportSceneTime(widget.request),
              ),
            ),
          ),
      ],
    );
  }

  /// 바탕과 만나는 위아래를 부드럽게 녹임 (선은 흐려지지 않게 장면에만)
  Widget _fadeVerticalEdges(Widget picture) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (Rect bounds) {
      final double fade = BsSizes.exportEdgeFadeHeight / bounds.height;
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          BsColors.background.withValues(alpha: 0),
          BsColors.background,
          BsColors.background,
          BsColors.background.withValues(alpha: 0),
        ],
        stops: <double>[0, fade, 1 - fade, 1],
      ).createShader(bounds);
    },
    child: picture,
  );

  /// 타구 선: 저장 영상과 같은 painter, 첫 출발 > 마지막 착지 구간을 진행률이 지나감
  Widget _buildLines() {
    final List<BallFlight> flights = _flights;
    if (flights.isEmpty) return const SizedBox.shrink();
    final Duration start = flights.first.points.first.time;
    final Duration end = flights.last.points.last.time;
    final Duration sceneTime = toExportSceneTime(widget.request);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        for (final BallFlight flight in flights)
          CustomPaint(
            painter: TrajectoryPainter.flight(
              flight: flight,
              style: widget.request.style,
              readPosition: () => start + (end - start) * _drawn.value,
              // 완료하면 꼬리만 남는 모양도 전체 선
              isFullPathVisible: widget.isCompleted,
              sceneTime: sceneTime,
              repaint: _drawn,
            ),
          ),
      ],
    );
  }
}

/// 화면에 그릴 타구 (선을 빼고 저장하면 없음)
List<BallFlight> _drawableFlightsOf(VideoExportRequest request) =>
    request.options.isTrajectoryIncluded
    ? <BallFlight>[
        for (final BallFlight flight in request.flights)
          if (flight.points.isNotEmpty) flight,
      ]
    : const <BallFlight>[];

/// 장면 시각: 카메라가 따라간 타구는 끝 장면, 아니면 임팩트(선의 시작)
Duration toExportSceneTime(VideoExportRequest request) {
  final List<BallFlight> flights = _drawableFlightsOf(request);
  final Duration? followed = ShotThumbnailFrame.desiredTimeOfFlights(flights);
  final Duration impact = flights.isEmpty
      ? request.trim?.start ?? ShotThumbnailFrame.defaultTime
      : flights.first.points.first.time;
  final Duration time = followed ?? impact;
  return time > ShotThumbnailFrame.defaultTime
      ? time
      : ShotThumbnailFrame.defaultTime;
}
