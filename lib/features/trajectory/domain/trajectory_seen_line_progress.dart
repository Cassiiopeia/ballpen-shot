import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/followed_path.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 관측 선 + 꼬리 점으로 만든 경로에서 각 점의 진행률
abstract final class TrajectorySeenLineProgress {
  /// 관측 점: 선에서 가장 가까운 자리, 꼬리 점: 경로의 그 점 자리
  static List<double> of({
    required FollowedPath path,
    required List<Offset> seenLine,
    required List<TrajectoryPoint> timedPoints,
    required int tailCount,
  }) {
    final int seenCount = timedPoints.length - tailCount;
    int nearest = 0;
    final List<double> progresses = <double>[];
    for (int index = 0; index < timedPoints.length; index++) {
      if (index >= seenCount) {
        progresses.add(
          path.knotParameters[seenLine.length + index - seenCount],
        );
        continue;
      }
      // 앞 점보다 뒤에서만 찾아 진행이 되돌아가지 않게, 끝 관측 점은 선 끝
      final Offset position = timedPoints[index].position;
      for (int sample = nearest + 1; sample < seenLine.length; sample++) {
        if ((seenLine[sample] - position).distance <
            (seenLine[nearest] - position).distance) {
          nearest = sample;
        }
      }
      if (index == seenCount - 1) nearest = seenLine.length - 1;
      progresses.add(index == 0 ? 0 : path.knotParameters[nearest]);
    }
    return progresses;
  }
}
