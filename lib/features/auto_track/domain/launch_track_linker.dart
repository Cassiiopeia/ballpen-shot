import 'dart:math' as math;

import 'analysis_settings.dart';
import 'moving_blob_detector.dart';
import 'rest_object_evidence.dart';

/// 발사 궤적의 한 점: 프레임 위치, 화면 좌표, 정지 위치에서 반직선 방향 거리·옆 거리
class LaunchTrackPoint {
  const LaunchTrackPoint({
    required this.frameIndex,
    required this.centerX,
    required this.centerY,
    required this.alongDistance,
    required this.sideDistance,
    required this.area,
  });

  final int frameIndex;
  final double centerX;
  final double centerY;
  final double alongDistance;
  final double sideDistance;
  final int area;
}

/// 발사 궤적 연결: 정지 위치에서 뻗는 반직선 위로 프레임마다 더 멀어지는 밝은 물체 잇기
/// 연결 조건 5개: 반직선 근처, 앞으로 전진, 화면 속도가 빨라지지 않음, 갑자기 멈추지 않음, 크기가 커지지 않음
/// 선택: 3점 이상 궤적 중 점 수 x 초반 속도가 가장 큰 것 (공은 임팩트 지점을 떠나는 가장 빠른 물체)
abstract final class LaunchTrackLinker {
  // 첫 점 면적 상한: 정지 공 면적 대비 배수 + 여유 (노출 번짐 감안)
  static const double maximumSeedAreaRatio = 4;
  static const double seedAreaAllowance = 8;
  // 한 프레임 최소 전진 (지름 대비 비율)
  static const double minimumAdvanceRatio = 0.2;
  // 반직선에서 벗어나도 되는 거리: 기본(픽셀) + 진행 거리 대비 비율
  static const double baseSideTolerance = 2.0;
  static const double sideToleranceRatio = 0.025;
  // 걸음 증가 허용: 직전 걸음 대비 배수 + 여유 (픽셀)
  static const double maximumStepGrowthRatio = 1.25;
  static const double stepGrowthAllowance = 1.0;
  // 면적 증가 허용: 직전 면적 대비 배수 + 여유 (픽셀)
  static const double maximumAreaGrowthRatio = 1.5;
  static const double areaGrowthAllowance = 6;
  // 걸음 감소 하한 (직전 걸음 대비 비율): 원근으로 줄어드는 공은 프레임마다 0.35배 이상 유지
  // 첫 걸음은 임팩트 시각 오차로 직전 걸음이 3배쯤 부풀 수 있어 느슨하게
  static const double minimumStepRatio = 0.25;
  static const double minimumFirstStepRatio = 0.1;
  // 다음 걸음 예상: 직전 걸음 대비 비율, 예상과의 차이 가중치
  static const double expectedStepRatio = 0.8;
  static const double stepMismatchWeight = 0.3;
  // 궤적 비교 대상 최소 점 수 (2점은 아무 물체 둘로도 만들어짐)
  static const int minimumComparablePointCount = 3;
  // 임팩트 시각 오차 감안: 첫 걸음 상한 계산에 쓰는 경과 프레임 보정과 하한
  static const double impactTimingSlackFrames = 0.2;
  static const double minimumElapsedFrames = 0.3;
  // 오래 이어진 궤적: 발사 궤적 창 프레임 수 대비 점 수 하한
  static const double longTrackWindowRatio = 0.75;

  /// blobsByFrame: 임팩트 프레임부터의 프레임별 물체 (프레임 위치 오름차순 키)
  static List<LaunchTrackPoint> link({
    required Map<int, List<MovingBlob>> blobsByFrame,
    required double anchorX,
    required double anchorY,
    required double diameter,
    required int impactFrameIndex,
    required AnalysisSettings settings,
    bool shouldPreferLongBallSizedTrack = false,
  }) {
    final List<int> frameIndices = blobsByFrame.keys.toList()..sort();
    final double restArea = math.pi * math.pow(diameter / 2, 2);
    final List<List<LaunchTrackPoint>> tracks = <List<LaunchTrackPoint>>[];
    for (final int seedFrameIndex in frameIndices.take(
      settings.trackSeedFrames,
    )) {
      for (final MovingBlob seedBlob in blobsByFrame[seedFrameIndex]!) {
        final double offsetX = seedBlob.centerX - anchorX;
        final double offsetY = seedBlob.centerY - anchorY;
        final double seedDistance = math.sqrt(
          offsetX * offsetX + offsetY * offsetY,
        );
        final bool canStartTrack =
            seedBlob.isBrighter &&
            seedDistance >= diameter &&
            seedBlob.area <=
                maximumSeedAreaRatio * restArea + seedAreaAllowance;
        if (!canStartTrack) continue;
        tracks.add(
          _extendTrack(
            seedPoint: LaunchTrackPoint(
              frameIndex: seedFrameIndex,
              centerX: seedBlob.centerX,
              centerY: seedBlob.centerY,
              alongDistance: seedDistance,
              sideDistance: 0,
              area: seedBlob.area,
            ),
            directionX: offsetX / seedDistance,
            directionY: offsetY / seedDistance,
            frameIndices: frameIndices,
            blobsByFrame: blobsByFrame,
            anchorX: anchorX,
            anchorY: anchorY,
            diameter: diameter,
            impactFrameIndex: impactFrameIndex,
            settings: settings,
          ),
        );
      }
    }
    final List<LaunchTrackPoint> strongestTrack = _selectStrongestTrack(
      tracks,
      impactFrameIndex,
    );
    if (!shouldPreferLongBallSizedTrack) return strongestTrack;
    // 가장 센 것이 공보다 작은 파편이어도, 오래 이어진 공 크기 궤적이 있으면 그것
    final List<List<LaunchTrackPoint>> longBallTracks =
        <List<LaunchTrackPoint>>[
          for (final List<LaunchTrackPoint> track in tracks)
            if (track.length >=
                    longTrackWindowRatio * settings.trackWindowFrames &&
                track.first.area >=
                    RestObjectEvidence.minimumFirstBlobAreaRatio * restArea)
              track,
        ];
    return longBallTracks.isEmpty
        ? strongestTrack
        : _selectStrongestTrack(longBallTracks, impactFrameIndex);
  }

  /// 시작점에서 뒤 프레임으로 조건에 맞는 물체를 하나씩 이어 붙임
  static List<LaunchTrackPoint> _extendTrack({
    required LaunchTrackPoint seedPoint,
    required double directionX,
    required double directionY,
    required List<int> frameIndices,
    required Map<int, List<MovingBlob>> blobsByFrame,
    required double anchorX,
    required double anchorY,
    required double diameter,
    required int impactFrameIndex,
    required AnalysisSettings settings,
  }) {
    final List<LaunchTrackPoint> track = <LaunchTrackPoint>[seedPoint];
    // 첫 걸음 상한: 임팩트 뒤 정지 위치에서 첫 점까지 온 평균 속도
    double lastStep =
        seedPoint.alongDistance /
        math.max(
          seedPoint.frameIndex - impactFrameIndex - impactTimingSlackFrames,
          minimumElapsedFrames,
        );
    int missedFrames = 0;
    for (final int frameIndex in frameIndices) {
      if (frameIndex <= seedPoint.frameIndex) continue;
      final LaunchTrackPoint lastPoint = track.last;
      final int frameGap = frameIndex - lastPoint.frameIndex;
      final LaunchTrackPoint? bestPoint = _findBestNextPoint(
        blobs: blobsByFrame[frameIndex]!,
        frameIndex: frameIndex,
        track: track,
        lastStep: lastStep,
        directionX: directionX,
        directionY: directionY,
        anchorX: anchorX,
        anchorY: anchorY,
        diameter: diameter,
      );
      if (bestPoint == null) {
        missedFrames++;
        if (missedFrames > settings.maximumMissedTrackFrames) break;
        continue;
      }
      lastStep = (bestPoint.alongDistance - lastPoint.alongDistance) / frameGap;
      missedFrames = 0;
      track.add(bestPoint);
    }
    return track;
  }

  /// 한 프레임의 물체 중 연결 조건 5개를 모두 만족하고 비용(옆 거리 + 걸음 예상 차이)이 가장 작은 점
  static LaunchTrackPoint? _findBestNextPoint({
    required List<MovingBlob> blobs,
    required int frameIndex,
    required List<LaunchTrackPoint> track,
    required double lastStep,
    required double directionX,
    required double directionY,
    required double anchorX,
    required double anchorY,
    required double diameter,
  }) {
    final LaunchTrackPoint lastPoint = track.last;
    final int frameGap = frameIndex - lastPoint.frameIndex;
    LaunchTrackPoint? bestPoint;
    double bestCost = double.infinity;
    for (final MovingBlob blob in blobs) {
      final double relativeX = blob.centerX - anchorX;
      final double relativeY = blob.centerY - anchorY;
      final double alongDistance =
          relativeX * directionX + relativeY * directionY;
      final double sideDistance =
          (relativeX * directionY - relativeY * directionX).abs();
      final double step = (alongDistance - lastPoint.alongDistance) / frameGap;
      final bool isOnRay =
          alongDistance >
              lastPoint.alongDistance + minimumAdvanceRatio * diameter &&
          sideDistance < baseSideTolerance + sideToleranceRatio * alongDistance;
      final bool isNotAccelerating =
          step <= maximumStepGrowthRatio * lastStep + stepGrowthAllowance;
      final bool isNotStopping =
          step >=
          (track.length > 1 ? minimumStepRatio : minimumFirstStepRatio) *
              lastStep;
      final bool isNotGrowing =
          blob.area <=
          maximumAreaGrowthRatio * lastPoint.area + areaGrowthAllowance;
      if (!blob.isBrighter ||
          !isOnRay ||
          !isNotAccelerating ||
          !isNotStopping ||
          !isNotGrowing) {
        continue;
      }
      final double cost =
          sideDistance +
          (track.length > 1
              ? stepMismatchWeight * (step - expectedStepRatio * lastStep).abs()
              : 0);
      if (cost < bestCost) {
        bestCost = cost;
        bestPoint = LaunchTrackPoint(
          frameIndex: frameIndex,
          centerX: blob.centerX,
          centerY: blob.centerY,
          alongDistance: alongDistance,
          sideDistance: sideDistance,
          area: blob.area,
        );
      }
    }
    return bestPoint;
  }

  static List<LaunchTrackPoint> _selectStrongestTrack(
    List<List<LaunchTrackPoint>> tracks,
    int impactFrameIndex,
  ) {
    List<LaunchTrackPoint> strongestTrack = <LaunchTrackPoint>[];
    double strongestScore = double.negativeInfinity;
    List<LaunchTrackPoint> longestTrack = <LaunchTrackPoint>[];
    for (final List<LaunchTrackPoint> track in tracks) {
      if (track.length > longestTrack.length) longestTrack = track;
      if (track.length < minimumComparablePointCount) continue;
      // 점 수 x 임팩트부터 첫 점까지 평균 속도(픽셀/프레임)
      final double score =
          track.length *
          track.first.alongDistance /
          (track.first.frameIndex - impactFrameIndex + 0.5);
      if (score > strongestScore) {
        strongestScore = score;
        strongestTrack = track;
      }
    }
    return strongestTrack.isEmpty ? longestTrack : strongestTrack;
  }
}
