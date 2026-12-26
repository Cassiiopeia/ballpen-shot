import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_layout.dart';
import 'package:ballpen_shot/features/library/domain/shot_thumbnail_frame.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 저장 장면: 저장하는 영상의 한 장 위에 실제 궤적이 진행률만큼 그려짐
/// 장면 한 장 읽기 > 영상 자리 맞추기(자르지 않음, 남는 곳은 흐린 같은 장면) > 어둠 > 선
class ExportStageScene extends ConsumerStatefulWidget {
  const ExportStageScene({
    super.key,
    required this.request,
    required this.progress,
    required this.isCompleted,
    required this.isFailed,
  });

  final VideoExportRequest request;
  // 0..1 실제 내보내기 진행률
  final double progress;
  final bool isCompleted;
  final bool isFailed;

  @override
  ConsumerState<ExportStageScene> createState() => _ExportStageSceneState();
}

class _ExportStageSceneState extends ConsumerState<ExportStageScene>
    with SingleTickerProviderStateMixin {
  // 어둠의 짙기: 만드는 중, 완료, 실패
  static const double _runningShade = 0.34;
  static const double _completedShade = 0.08;
  static const double _failedShade = 0.68;
  static const double _failedLineOpacity = 0.45;

  late final AnimationController _drawn = AnimationController(vsync: this);
  Uint8List? _frameBytes;

  @override
  void initState() {
    super.initState();
    unawaited(_readFrame());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _followProgress();
  }

  @override
  void didUpdateWidget(ExportStageScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool isNewVideo =
        oldWidget.request.sourceVideoPath != widget.request.sourceVideoPath;
    if (isNewVideo) {
      _drawn.value = 0;
      unawaited(_readFrame());
    }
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

  /// 영상마다 한 장 (못 읽으면 검은 바탕에 선만)
  Future<void> _readFrame() async {
    final String videoPath = widget.request.sourceVideoPath;
    final Uint8List? bytes = await ref
        .read(videoSceneFrameReaderProvider)
        .readFrame(videoPath, _sceneTime);
    if (!mounted || videoPath != widget.request.sourceVideoPath) return;
    setState(() => _frameBytes = bytes);
  }

  List<BallFlight> get _flights => widget.request.options.isTrajectoryIncluded
      ? <BallFlight>[
          for (final BallFlight flight in widget.request.flights)
            if (flight.points.isNotEmpty) flight,
        ]
      : const <BallFlight>[];

  /// 장면 시각: 카메라가 따라간 타구는 끝 장면, 아니면 임팩트(선의 시작)
  Duration get _sceneTime {
    final List<BallFlight> flights = _flights;
    final Duration? followed = ShotThumbnailFrame.desiredTimeOfFlights(flights);
    final Duration impact = flights.isEmpty
        ? widget.request.trim?.start ?? ShotThumbnailFrame.defaultTime
        : flights.first.points.first.time;
    final Duration time = followed ?? impact;
    return time > ShotThumbnailFrame.defaultTime
        ? time
        : ShotThumbnailFrame.defaultTime;
  }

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
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildBlurredFill(),
            // 가로 영상은 화면보다 낮고, 꽉 채운 세로 영상은 화면보다 넓음
            OverflowBox(
              minWidth: video.width,
              maxWidth: video.width,
              minHeight: video.height,
              maxHeight: video.height,
              child: _buildVideo(context),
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

  /// 남는 곳: 같은 장면을 아주 작게 풀어 늘려 흐리게 (프레임마다 흐림 필터를 돌리지 않음)
  Widget _buildBlurredFill() {
    final Uint8List? bytes = _frameBytes;
    if (bytes == null) return const ColoredBox(color: BsColors.background);
    return ColoredBox(
      color: BsColors.background,
      child: Opacity(
        opacity: 1 - _runningShade,
        child: Image(
          image: ResizeImage(
            MemoryImage(bytes),
            width: BsSizes.exportBlurSourceWidthPixels,
          ),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
      ),
    );
  }

  /// 영상 자리: 장면 > 어둠 > 선 (좌우 반전 저장이면 장면과 선을 함께 뒤집음)
  Widget _buildVideo(BuildContext context) {
    final Uint8List? bytes = _frameBytes;
    final Duration duration = BsMotion.resolve(context, BsMotion.exportReveal);
    final double shade = widget.isFailed
        ? _failedShade
        : widget.isCompleted
        ? _completedShade
        : _runningShade;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        const ColoredBox(color: BsColors.background),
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
        Transform.flip(
          flipX: widget.request.isMirrored,
          child: AnimatedOpacity(
            duration: duration,
            opacity: widget.isFailed ? _failedLineOpacity : 1,
            child: RepaintBoundary(child: _buildLines()),
          ),
        ),
      ],
    );
  }

  /// 타구 선: 저장 영상과 같은 painter, 첫 출발 > 마지막 착지 구간을 진행률이 지나감
  Widget _buildLines() {
    final List<BallFlight> flights = _flights;
    if (flights.isEmpty) return const SizedBox.shrink();
    final Duration start = flights.first.points.first.time;
    final Duration end = flights.last.points.last.time;
    final Duration sceneTime = _sceneTime;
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
