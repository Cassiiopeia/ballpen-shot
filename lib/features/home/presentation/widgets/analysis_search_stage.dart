import 'dart:io';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_search_scene.dart';

/// 분석 시트의 장면: 샷의 첫 장면과 찾은 타구를 탐색 장면에 넘김
class AnalysisSearchStage extends StatelessWidget {
  const AnalysisSearchStage({
    super.key,
    required this.shot,
    required this.thumbnailFilePath,
    required this.isSearching,
  });

  final Shot shot;
  final String thumbnailFilePath;
  final bool isSearching;

  @override
  Widget build(BuildContext context) {
    final List<BallFlight> flights = shot.content.flights;
    final Duration frameTime = shot.thumbnailFrameTime ?? Duration.zero;
    return BsSearchScene(
      image: FileImage(File(thumbnailFilePath)),
      aspectRatio: shot.videoAspectRatio,
      isSearching: isSearching,
      isFound: flights.isNotEmpty,
      isMirrored: shot.content.isMirrored,
      points: <Offset>[
        if (flights.isNotEmpty)
          for (final point in flights.first.pointsInFrameAt(frameTime))
            point.position,
      ],
      paths: <List<Offset>>[
        for (final BallFlight flight in flights)
          flight.curveSamplesInFrameAt(frameTime),
      ],
      buildLine: (Size videoSize) => Stack(
        fit: StackFit.expand,
        children: <Widget>[
          for (final BallFlight flight in flights)
            CustomPaint(
              painter: TrajectoryPainter.flightThumbnail(
                flight: flight,
                thumbnailFrameTime: shot.thumbnailFrameTime,
                style: shot.content.style,
                visibleWidthPixels: videoSize.width,
              ),
            ),
        ],
      ),
    );
  }
}
