import 'dart:math' as math;
import 'dart:typed_data';

import 'heatmap_plane.dart';

/// 정지 공 자취: 위치(히트맵 px, 정지 구간 중앙값), 순번 3개(히트맵 목록 기준), 전체 평균 값
class RestTrack {
  const RestTrack({
    required this.x,
    required this.y,
    required this.startIndex,
    required this.restEndIndex,
    required this.endIndex,
    required this.meanValue,
  });

  final double x;
  final double y;
  // 정지 구간 시작 순번
  final int startIndex;
  // 정지 구간 마지막 순번
  final int restEndIndex;
  // 자취 마지막 순번
  final int endIndex;
  final double meanValue;
}

/// 정지 공 이탈 사건: 이탈 프레임, 위치(기준 좌표 px), 정지 시작 프레임, 점수(자취 평균 값)
class RestBallEvent {
  const RestBallEvent({
    required this.departureFrame,
    required this.x,
    required this.y,
    required this.restStartFrame,
    required this.score,
  });

  final int departureFrame;
  final double x;
  final double y;
  final int restStartFrame;
  final double score;
}

/// 자취 점: 히트맵 순번, 위치(히트맵 px), 봉우리 값
typedef _TrackPoint = ({int index, double x, double y, double value});

/// 창 히트맵 > 정지 공 자취(K 연속 정지 문턱 이상, 위치 변동 1.5px 이내) > 이탈 프레임 사건
/// 문턱 비교는 float32 (numpy float32 히트맵 <-> 파이썬 실수 비교와 동일)
abstract final class RestBallEventFinder {
  // K: 정지 공 연속 프레임 수
  static const int restFrames = 10;
  // 정지 공 위치 변동 상한 (원본 px, 축소 배율로 나눠 씀)
  static const double _restMotionPixels = 1.5;
  // 극대점 판정 창 반경 (5x5, 축소 px)
  static const int _peakWindowRadius = 2;
  // 프레임당 봉우리 수 상한 (직접 호출 경로: 6 x 2)
  static const int _maximumPeaksPerFrame = 12;
  // 프레임 사이 같은 점으로 잇는 거리 (축소 px)
  static const double _linkPixels = 2.0;
  // 정지 공 자리 값 = 이 반경 안 최대 (축소 px)
  static const int _spotRadius = 2;
  // 이탈 허용 범위: 후보 프레임 기준 -0.2s ~ +0.3s
  static const double _departureBeforeSeconds = 0.2;
  static const double _departureAfterSeconds = 0.3;

  /// 프레임 극대점: 문턱 이상 5x5 최대 > 값 내림차순 12개 > 3x3 무게중심 보정
  static List<HeatmapPeak> findFramePeaks(HeatmapPlane heatmap, double floor) {
    final double floorValue = _toFloat32(floor);
    final Float32List heatmapValues = heatmap.values;
    final List<int> peakPositions = <int>[];
    for (int position = 0; position < heatmapValues.length; position++) {
      if (heatmapValues[position] >= floorValue &&
          _isWindowMaximum(heatmap, position)) {
        peakPositions.add(position);
      }
    }
    // 값 내림차순 (같은 값은 행 우선 순서 유지)
    peakPositions.sort((int first, int second) {
      final int byValue = heatmapValues[second].compareTo(heatmapValues[first]);
      return byValue != 0 ? byValue : first.compareTo(second);
    });
    return <HeatmapPeak>[
      for (final int position in peakPositions.take(_maximumPeaksPerFrame))
        _toCentroidPeak(heatmap, position),
    ];
  }

  /// 정지 공 자취: 프레임 봉우리 잇기 > K 프레임 정지 창 있는 자취만
  static List<RestTrack> findRestTracks(
    List<HeatmapPlane> heatmaps,
    double restThreshold,
    int downscale,
  ) {
    final double motionLimit = _restMotionPixels / downscale;
    final List<RestTrack> restTracks = <RestTrack>[];
    for (final List<_TrackPoint> points in _linkPeakTracks(
      heatmaps,
      restThreshold,
    )) {
      final RestTrack? restTrack = _toRestTrack(points, motionLimit);
      if (restTrack != null) {
        restTracks.add(restTrack);
      }
    }
    return restTracks;
  }

  /// 정지 공 자리 값 [프레임 수]: 반올림 위치(짝수 반올림) 반경 2 안 최대
  static Float32List spotValues(
    List<HeatmapPlane> heatmaps,
    double x,
    double y,
  ) {
    final Float32List spot = Float32List(heatmaps.length);
    final int centerColumn = _roundHalfToEven(x);
    final int centerRow = _roundHalfToEven(y);
    for (int index = 0; index < heatmaps.length; index++) {
      final HeatmapPlane heatmap = heatmaps[index];
      final int firstRow = math.max(0, centerRow - _spotRadius);
      final int endRow = math.min(heatmap.height, centerRow + _spotRadius + 1);
      final int firstColumn = math.max(0, centerColumn - _spotRadius);
      final int endColumn = math.min(
        heatmap.width,
        centerColumn + _spotRadius + 1,
      );
      double maximum = double.negativeInfinity;
      for (int row = firstRow; row < endRow; row++) {
        for (int column = firstColumn; column < endColumn; column++) {
          maximum = math.max(maximum, heatmap.valueAt(column, row));
        }
      }
      spot[index] = maximum;
    }
    return spot;
  }

  /// 정지 끝 뒤 처음 사라짐 문턱 미만 순번 또는 null
  /// (뒤 returnFrames 안에 정지 문턱 이상 재등장 = 가림으로 보고 건너뜀)
  static int? findDepartureIndex(
    Float32List spotSeries,
    int restEndIndex,
    double restThreshold,
    double goneThreshold,
    int returnFrames,
  ) {
    final double restValue = _toFloat32(restThreshold);
    final double goneValue = _toFloat32(goneThreshold);
    for (int index = restEndIndex + 1; index < spotSeries.length; index++) {
      if (spotSeries[index] >= goneValue) {
        continue;
      }
      final int returnEnd = math.min(
        spotSeries.length,
        index + 1 + returnFrames,
      );
      bool hasReturned = false;
      for (int later = index + 1; later < returnEnd; later++) {
        if (spotSeries[later] >= restValue) {
          hasReturned = true;
          break;
        }
      }
      if (!hasReturned) {
        return index;
      }
    }
    return null;
  }

  /// 창 히트맵 > 사건 목록: 정지 자취 > 자리 값 > 이탈 > 허용 범위 > 점수 내림차순(안정 정렬)
  static List<RestBallEvent> findEvents({
    required List<HeatmapPlane> heatmaps,
    required List<int> frameNumbers,
    required double originX,
    required double originY,
    required int downscale,
    required double restThreshold,
    required double goneThreshold,
    required int allowedFirstFrame,
    required int allowedLastFrame,
    required int returnFrames,
  }) {
    final List<RestBallEvent> events = <RestBallEvent>[];
    for (final RestTrack track in findRestTracks(
      heatmaps,
      restThreshold,
      downscale,
    )) {
      final int? departureIndex = findDepartureIndex(
        spotValues(heatmaps, track.x, track.y),
        track.restEndIndex,
        restThreshold,
        goneThreshold,
        returnFrames,
      );
      if (departureIndex == null) {
        continue;
      }
      final int departureFrame = frameNumbers[departureIndex];
      if (departureFrame < allowedFirstFrame ||
          departureFrame > allowedLastFrame) {
        continue;
      }
      events.add(
        RestBallEvent(
          departureFrame: departureFrame,
          x: originX + track.x * downscale,
          y: originY + track.y * downscale,
          restStartFrame: frameNumbers[track.startIndex],
          score: track.meanValue,
        ),
      );
    }
    return _sortByScoreDescending(events);
  }

  /// 타구음 후보 > 이탈 허용 프레임 범위 (후보 -0.2s ~ +0.3s, 짝수 반올림)
  static ({int first, int last}) findAllowedDepartureRange(
    int centerFrame,
    double framesPerSecond,
  ) => (
    first:
        centerFrame -
        _roundHalfToEven(_departureBeforeSeconds * framesPerSecond),
    last:
        centerFrame +
        _roundHalfToEven(_departureAfterSeconds * framesPerSecond),
  );

  /// 5x5 창(영역 안으로 자름)에서 더 큰 값이 없는지
  static bool _isWindowMaximum(HeatmapPlane heatmap, int position) {
    final int row = position ~/ heatmap.width;
    final int column = position % heatmap.width;
    final double center = heatmap.values[position];
    final int endRow = math.min(heatmap.height, row + _peakWindowRadius + 1);
    final int endColumn = math.min(
      heatmap.width,
      column + _peakWindowRadius + 1,
    );
    for (int y = math.max(0, row - _peakWindowRadius); y < endRow; y++) {
      for (
        int x = math.max(0, column - _peakWindowRadius);
        x < endColumn;
        x++
      ) {
        if (heatmap.valueAt(x, y) > center) {
          return false;
        }
      }
    }
    return true;
  }

  /// 봉우리 칸 > 3x3 무게중심 위치(영역 안으로 자름) + 칸 값
  static HeatmapPeak _toCentroidPeak(HeatmapPlane heatmap, int position) {
    final int row = position ~/ heatmap.width;
    final int column = position % heatmap.width;
    double weight = 0, weightedX = 0, weightedY = 0;
    final int endRow = math.min(heatmap.height, row + 2);
    final int endColumn = math.min(heatmap.width, column + 2);
    for (int y = math.max(0, row - 1); y < endRow; y++) {
      for (int x = math.max(0, column - 1); x < endColumn; x++) {
        final double cellValue = heatmap.valueAt(x, y);
        weight += cellValue;
        weightedX += x * cellValue;
        weightedY += y * cellValue;
      }
    }
    return HeatmapPeak(
      x: weightedX / weight,
      y: weightedY / weight,
      probability: heatmap.values[position],
    );
  }

  /// 프레임마다 열린 자취 순서대로 가장 가까운 미사용 봉우리 잇기 > 닫힌 자취 + 남은 열린 자취
  static List<List<_TrackPoint>> _linkPeakTracks(
    List<HeatmapPlane> heatmaps,
    double restThreshold,
  ) {
    final List<List<_TrackPoint>> closedTracks = <List<_TrackPoint>>[];
    List<List<_TrackPoint>> openTracks = <List<_TrackPoint>>[];
    for (int index = 0; index < heatmaps.length; index++) {
      final List<HeatmapPeak> peaks = findFramePeaks(
        heatmaps[index],
        restThreshold,
      );
      final List<bool> isPeakUsed = List<bool>.filled(peaks.length, false);
      final List<List<_TrackPoint>> nextOpenTracks = <List<_TrackPoint>>[];
      for (final List<_TrackPoint> track in openTracks) {
        final int? nearest = _findNearestUnusedPeak(
          track.last,
          peaks,
          isPeakUsed,
        );
        if (nearest == null) {
          closedTracks.add(track);
          continue;
        }
        isPeakUsed[nearest] = true;
        track.add(_toTrackPoint(index, peaks[nearest]));
        nextOpenTracks.add(track);
      }
      // 이어지지 않은 봉우리 > 새 자취
      for (int peakIndex = 0; peakIndex < peaks.length; peakIndex++) {
        if (!isPeakUsed[peakIndex]) {
          nextOpenTracks.add(<_TrackPoint>[
            _toTrackPoint(index, peaks[peakIndex]),
          ]);
        }
      }
      openTracks = nextOpenTracks;
    }
    return closedTracks..addAll(openTracks);
  }

  /// 최근접 미사용 봉우리 순번 (같은 거리 = 앞 순번, 잇기 거리 초과면 null)
  static int? _findNearestUnusedPeak(
    _TrackPoint last,
    List<HeatmapPeak> peaks,
    List<bool> isPeakUsed,
  ) {
    int? nearest;
    double nearestDistance = double.infinity;
    for (int peakIndex = 0; peakIndex < peaks.length; peakIndex++) {
      if (isPeakUsed[peakIndex]) {
        continue;
      }
      final double distance = _distance(
        peaks[peakIndex].x - last.x,
        peaks[peakIndex].y - last.y,
      );
      if (distance < nearestDistance) {
        nearest = peakIndex;
        nearestDistance = distance;
      }
    }
    return nearestDistance <= _linkPixels ? nearest : null;
  }

  /// 자취 > 정지 자취 또는 null: 정지 창(K 프레임) 첫~끝 구간 중앙값 위치
  static RestTrack? _toRestTrack(List<_TrackPoint> points, double motionLimit) {
    if (points.length < restFrames) {
      return null;
    }
    int? firstStillStart;
    int lastStillStart = 0;
    for (int start = 0; start + restFrames <= points.length; start++) {
      if (_isStillWindow(
        points.sublist(start, start + restFrames),
        motionLimit,
      )) {
        firstStillStart ??= start;
        lastStillStart = start;
      }
    }
    if (firstStillStart == null) {
      return null;
    }
    final List<_TrackPoint> chosen = points.sublist(
      firstStillStart,
      lastStillStart + restFrames,
    );
    double valueSum = 0;
    for (final _TrackPoint point in points) {
      valueSum += point.value;
    }
    return RestTrack(
      x: _median(<double>[for (final _TrackPoint point in chosen) point.x]),
      y: _median(<double>[for (final _TrackPoint point in chosen) point.y]),
      startIndex: points[firstStillStart].index,
      restEndIndex: points[lastStillStart + restFrames - 1].index,
      endIndex: points.last.index,
      meanValue: valueSum / points.length,
    );
  }

  /// 창 안 모든 점이 중앙값 위치(x, y 따로)에서 상한 이내인지
  static bool _isStillWindow(List<_TrackPoint> window, double motionLimit) {
    final double medianX = _median(<double>[
      for (final _TrackPoint point in window) point.x,
    ]);
    final double medianY = _median(<double>[
      for (final _TrackPoint point in window) point.y,
    ]);
    return window.every(
      (_TrackPoint point) =>
          _distance(point.x - medianX, point.y - medianY) <= motionLimit,
    );
  }

  static _TrackPoint _toTrackPoint(int index, HeatmapPeak peak) =>
      (index: index, x: peak.x, y: peak.y, value: peak.probability);

  static double _distance(double deltaX, double deltaY) =>
      math.sqrt(deltaX * deltaX + deltaY * deltaY);

  /// 중앙값 (짝수 개 = 가운데 두 값 평균, np.median 동일)
  static double _median(List<double> samples) {
    samples.sort();
    final int middle = samples.length ~/ 2;
    return samples.length.isOdd
        ? samples[middle]
        : (samples[middle - 1] + samples[middle]) / 2;
  }

  /// 점수 내림차순 (같은 점수 = 원래 순서, 파이썬 sorted 동일)
  static List<RestBallEvent> _sortByScoreDescending(
    List<RestBallEvent> events,
  ) {
    final List<int> order =
        List<int>.generate(events.length, (int index) => index)
          ..sort((int first, int second) {
            final int byScore = events[second].score.compareTo(
              events[first].score,
            );
            return byScore != 0 ? byScore : first.compareTo(second);
          });
    return <RestBallEvent>[for (final int index in order) events[index]];
  }

  /// 짝수 반올림 (파이썬 round 동일: 2.5 > 2, 3.5 > 4)
  static int _roundHalfToEven(double number) {
    final double floored = number.floorToDouble();
    final double fraction = number - floored;
    final int lower = floored.toInt();
    if (fraction != 0.5) {
      return fraction > 0.5 ? lower + 1 : lower;
    }
    return lower.isEven ? lower : lower + 1;
  }

  /// 실수 > float32 값 (문턱을 히트맵 정밀도로 맞춤)
  static double _toFloat32(double threshold) =>
      (Float32List(1)..[0] = threshold)[0];
}
