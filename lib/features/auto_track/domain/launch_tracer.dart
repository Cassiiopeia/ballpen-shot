import 'dart:math' as math;

import 'analysis_settings.dart';
import 'camera_shift_estimator.dart';
import 'frame_blob_cache.dart';
import 'gray_frame.dart';
import 'launch_motion_fitter.dart';
import 'launch_track_linker.dart';
import 'moving_blob_detector.dart';
import 'rest_ball.dart';
import 'rest_object_evidence.dart';
import 'screen_trajectory_builder.dart';

/// 발사 궤적: 연결 점, 운동 맞춤(맞출 수 없으면 null), 화면 비율 좌표
typedef LaunchTrace = ({
  List<LaunchTrackPoint> track,
  LaunchMotion? motion,
  ScreenObservedPoints screenPoints,
});

/// 발사 궤적 추적: 움직이는 물체 연결 > 운동 맞춤 > 화면 비율 좌표, 초반 화면 속도
abstract final class LaunchTracer {
  /// 발사 궤적 연결 > 운동 맞춤 > 화면 비율 좌표
  static LaunchTrace trace(
    AnalysisSettings settings,
    List<AlignedFrame> alignedFrames,
    FrameBlobCache blobCache,
    RestBall restBall,
    int impactIndex, {
    bool isVerifiedBall = false,
  }) {
    final List<LaunchTrackPoint> track = _linkLaunchTrack(
      settings,
      alignedFrames,
      blobCache,
      restBall,
      impactIndex,
      isVerifiedBall,
    );
    return (
      track: track,
      motion: _fitMotion(settings, alignedFrames, restBall, impactIndex, track),
      screenPoints: ScreenTrajectoryBuilder.listObservedPoints(
        frames: alignedFrames,
        restBall: restBall,
        impactIndex: impactIndex,
        track: track,
      ),
    );
  }

  /// 발사 운동 맞춤 (점 2개 미만이거나 맞출 수 없으면 null)
  static LaunchMotion? _fitMotion(
    AnalysisSettings settings,
    List<AlignedFrame> alignedFrames,
    RestBall restBall,
    int impactIndex,
    List<LaunchTrackPoint> track,
  ) {
    final GrayFrame impactFrame = alignedFrames[impactIndex].frame;
    return LaunchMotionFitter.fit(
      track: track,
      toTimeSeconds: (int frameIndex) =>
          alignedFrames[frameIndex].frame.timeSeconds,
      impactFrameIndex: impactIndex,
      restBall: restBall,
      frameWidth: impactFrame.width,
      frameHeight: impactFrame.height,
      frameSeconds: settings.frameSeconds,
    );
  }

  /// 발사 궤적 연결: 임팩트 프레임부터 탐색 창만큼 움직이는 물체 검출 > 궤적 연결
  static List<LaunchTrackPoint> _linkLaunchTrack(
    AnalysisSettings settings,
    List<AlignedFrame> alignedFrames,
    FrameBlobCache blobCache,
    RestBall restBall,
    int impactIndex,
    bool isVerifiedBall,
  ) {
    final int firstBlobIndex = math.max(impactIndex, 1);
    final int lastBlobIndex = math.min(
      impactIndex + settings.trackWindowFrames,
      alignedFrames.length - 2,
    );
    final double threshold = blobCache.estimateThreshold(firstBlobIndex - 1);
    final Map<int, List<MovingBlob>> blobsByFrame = <int, List<MovingBlob>>{
      for (
        int frameIndex = firstBlobIndex;
        frameIndex <= lastBlobIndex;
        frameIndex++
      )
        frameIndex: blobCache.detect(frameIndex, threshold),
    };
    return LaunchTrackLinker.link(
      blobsByFrame: blobsByFrame,
      anchorX: restBall.centerX,
      anchorY: restBall.centerY,
      diameter: restBall.diameter,
      impactFrameIndex: impactIndex,
      settings: settings,
      shouldPreferLongBallSizedTrack: restBall.isWeaklySupported,
      isCredibleVerifiedLaunch: isVerifiedBall
          ? (List<LaunchTrackPoint> track) =>
                RestObjectEvidence.isCredibleVerifiedLaunch(track, restBall)
          : null,
    );
  }

  /// 궤적 초반 화면 속도를 공 지름 단위로 (지름/초)
  static double measureScreenSpeedDiameters(
    List<AlignedFrame> alignedFrames,
    List<LaunchTrackPoint> track,
    RestBall restBall,
  ) =>
      _measureScreenSpeed(
        track,
        (int frameIndex) => alignedFrames[frameIndex].frame.timeSeconds,
      ) /
      restBall.diameter;

  /// 궤적 초반 화면 속도(픽셀/초): 첫 점에서 최소 점 수 번째 점까지 이동 거리 / 걸린 시간
  static double _measureScreenSpeed(
    List<LaunchTrackPoint> track,
    double Function(int frameIndex) toTimeSeconds,
  ) {
    if (track.length < 2) return 0;
    final LaunchTrackPoint firstPoint = track.first;
    final LaunchTrackPoint speedPoint =
        track[math.min(track.length, AnalysisSettings.minimumTrackPointCount) -
            1];
    return (speedPoint.alongDistance - firstPoint.alongDistance) /
        (toTimeSeconds(speedPoint.frameIndex) -
            toTimeSeconds(firstPoint.frameIndex));
  }
}
