import 'dart:io';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_trajectory_image.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 칸 그림: 영상 첫 장면(없으면 빈 바탕) 위에 궤적 전체, 영상 비율로 칸을 채움
/// 궤적이 바뀌면 새 궤적으로 페이드 전환, 자동 분석이 끝나 궤적이 생기면 출발 쪽부터 그려지며 나타남
class ShotTilePreview extends StatefulWidget {
  const ShotTilePreview({
    super.key,
    required this.shot,
    required this.thumbnailFilePath,
  });

  final Shot shot;

  // null: 미리보기 없음 > 궤적만
  final String? thumbnailFilePath;

  @override
  State<ShotTilePreview> createState() => _ShotTilePreviewState();
}

class _ShotTilePreviewState extends State<ShotTilePreview>
    with SingleTickerProviderStateMixin {
  // 0..1 궤적이 보이는 가로 비율 (평소 1)
  late final AnimationController _flightRevealController = AnimationController(
    vsync: this,
    duration: BsMotion.flightReveal,
    value: 1,
  );

  @override
  void didUpdateWidget(ShotTilePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isAnalysisJustFinished(oldWidget.shot) &&
        widget.shot.content.flights.isNotEmpty &&
        !BsMotion.isReduced(context)) {
      _flightRevealController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _flightRevealController.dispose();
    super.dispose();
  }

  /// 분석 대기·진행 중이던 샷의 분석이 방금 끝났는지
  bool _isAnalysisJustFinished(Shot previousShot) =>
      previousShot.analysis?.status == ShotAnalysisStatus.pending &&
      widget.shot.analysis?.status == ShotAnalysisStatus.finished;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size coverSize = _calculateCoverSize(constraints.biggest);
        return ClipRect(
          child: OverflowBox(
            maxWidth: coverSize.width,
            maxHeight: coverSize.height,
            child: SizedBox.fromSize(
              size: coverSize,
              // 영상과 궤적을 함께 뒤집음 (편집 화면과 같은 규칙)
              child: Transform.flip(
                flipX: widget.shot.content.isMirrored,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    _buildThumbnail(context, coverSize),
                    AnimatedBuilder(
                      animation: _flightRevealController,
                      builder: (BuildContext context, Widget? trajectories) =>
                          ClipRect(
                            clipper: _HorizontalRevealClipper(
                              BsMotion.curve.transform(
                                _flightRevealController.value,
                              ),
                            ),
                            child: trajectories,
                          ),
                      child: AnimatedSwitcher(
                        duration: BsMotion.slow,
                        switchInCurve: BsMotion.curve,
                        switchOutCurve: BsMotion.curve,
                        child: _buildTrajectories(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 타구마다 궤적 전체를 그림 (곡선은 타구가 한 번 계산해 보관)
  Widget _buildTrajectories() {
    final List<BallFlight> flights = widget.shot.content.flights;
    final Duration? thumbnailFrameTime = widget.shot.thumbnailFrameTime;
    return SizedBox.expand(
      key: ObjectKey(flights),
      child: ShotTileTrajectoryImage(
        painters: <CustomPainter>[
          for (final BallFlight flight in flights)
            TrajectoryPainter.thumbnail(
              curve: flight.curve,
              cameraMotion: flight.cameraMotion,
              thumbnailFrameTime: thumbnailFrameTime,
              // 사진이 첫 장면인데 카메라가 따라 움직였으면 착지 링이 엉뚱한 곳이라 생략 (끝 프레임 사진으로 바뀌기 전)
              isLandingEnd:
                  flight.isLandingEnd &&
                  (thumbnailFrameTime != null ||
                      flight.isLandingSameInThumbnail),
              style: widget.shot.content.style,
            ),
        ],
      ),
    );
  }

  /// 칸을 빈틈없이 덮는 영상 비율 크기
  Size _calculateCoverSize(Size tileSize) {
    final double videoAspectRatio = widget.shot.videoAspectRatio;
    final bool isVideoWiderThanTile =
        videoAspectRatio > tileSize.width / tileSize.height;
    return isVideoWiderThanTile
        ? Size(tileSize.height * videoAspectRatio, tileSize.height)
        : Size(tileSize.width, tileSize.width / videoAspectRatio);
  }

  /// 미리보기 그림: 칸 크기에 맞춰 작게 디코드, 읽지 못하면 빈 바탕
  Widget _buildThumbnail(BuildContext context, Size coverSize) {
    final String? thumbnailFilePath = widget.thumbnailFilePath;
    if (thumbnailFilePath == null) return const SizedBox.shrink();
    final double devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    return Image.file(
      File(thumbnailFilePath),
      fit: BoxFit.cover,
      cacheWidth: (coverSize.width * devicePixelRatio).round(),
      gaplessPlayback: true,
      excludeFromSemantics: true,
      frameBuilder:
          (BuildContext context, Widget image, int? frame, bool isLoadedNow) {
            if (isLoadedNow) return image;
            return AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: BsMotion.normal,
              curve: BsMotion.curve,
              child: image,
            );
          },
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
          const SizedBox.shrink(),
    );
  }
}

/// 왼쪽부터 visibleFraction만큼만 보이게 자름
class _HorizontalRevealClipper extends CustomClipper<Rect> {
  const _HorizontalRevealClipper(this.visibleFraction);

  final double visibleFraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * visibleFraction, size.height);

  @override
  bool shouldReclip(_HorizontalRevealClipper oldClipper) =>
      oldClipper.visibleFraction != visibleFraction;
}
