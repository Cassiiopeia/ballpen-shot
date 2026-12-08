import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_descent_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_gap_candidate_builder.dart';
import 'package:ballpen_shot/features/auto_track/application/scene_cut_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/stage_time_limit.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_gap_bridger.dart';
import 'package:ballpen_shot/features/auto_track/domain/projective_parabola.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

/// 끊긴 비행 잇기 단계 (#177, 카메라 움직임 단계 뒤, 규칙·모델 공통): 점이 있는 후보마다
/// 장면 컷 찾기(숨김 시각) > 끝까지 상승 중이면 하강 재등장 탐색 > 카메라 움직임 다시 추정 > 투영 포물선 신뢰 판정
/// 채택: 상승 + 가상 점(빈 구간) + 하강, 가상 구간 표시. 탈락·하강 없음: 외삽 없이 끝 0.1초만 가상 구간(옅게)
/// 영역 읽기를 못 하는 소스는 장면 컷만 찾음. 선택 단계: 후보마다 시간 상한·읽기 실패면 그 후보는 잇기 전 결과 그대로 (#281)
abstract final class FlightGapBridgeStage {
  // 장면 컷을 찾는 범위 (마지막 점 뒤 초): 하강 탐색 4초 + 페이드 아웃 1.8초를 덮음
  static const double sceneCutSearchSecondsAfterLastPoint = 6;
  // 하강이 없을 때 옅게 사라지는 끝 구간 길이
  static const Duration riseOnlyFadeDuration = Duration(milliseconds: 100);
  // 후보 하나 시간 상한 (실측: iPhone 15 Pro 2~3초, SM-F766N 뒤 화면 약 16초)
  static const Duration candidateTimeLimit = Duration(seconds: 30);
  static const String _stageName = 'flightGapBridge';
  // 진행률 중 이 단계의 구간 끝 (시작은 카메라 움직임 끝)
  static const double progressEnd = 0.97;

  static Future<AutoTrackResult> apply({
    required AutoTrackResult trackedResult,
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required Duration chunkTimeout,
  }) async {
    final int candidateCount =
        trackedResult.confirmedShots.length +
        trackedResult.possibleShots.length;
    int doneCount = 0;
    Future<List<AutoTrackCandidate>> applyAll(
      List<AutoTrackCandidate> candidates,
    ) async {
      final List<AutoTrackCandidate> applied = <AutoTrackCandidate>[];
      for (final AutoTrackCandidate candidate in candidates) {
        applied.add(
          candidate.points.isEmpty
              ? candidate
              : await run.timeStage(
                  _stageName,
                  () => _applyOneOrKeep(
                    candidate,
                    frameSource,
                    videoInfo,
                    run,
                    chunkTimeout,
                  ),
                ),
        );
        run.report(
          AutoTrackStage.buildingTrajectory,
          CameraMotionStage.progressEnd +
              (progressEnd - CameraMotionStage.progressEnd) *
                  ++doneCount /
                  candidateCount,
        );
      }
      return applied;
    }

    return AutoTrackResult(
      confirmedShots: await applyAll(trackedResult.confirmedShots),
      possibleShots: await applyAll(trackedResult.possibleShots),
      framesPerSecond: trackedResult.framesPerSecond,
      stageMilliseconds: trackedResult.stageMilliseconds,
      videoDurationSeconds: trackedResult.videoDurationSeconds,
    );
  }

  /// 후보 하나 적용: 시간 상한 초과·읽기 실패면 원래 후보 그대로 (취소는 그대로 전달)
  static Future<AutoTrackCandidate> _applyOneOrKeep(
    AutoTrackCandidate candidate,
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
  ) async {
    final StageTimeLimit timeLimit = StageTimeLimit(candidateTimeLimit);
    try {
      return await _applyOne(
        candidate,
        frameSource,
        videoInfo,
        run,
        chunkTimeout,
        timeLimit,
      );
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(
        autoTrackAnalyzeLogTag,
        'flight gap skipped : impact=${candidate.impactTime.inMilliseconds}ms'
        ' elapsed=${timeLimit.elapsed.inMilliseconds}ms > kept',
        error: error,
      );
      return candidate;
    }
  }

  /// 후보 하나: 장면 컷 > (상승 중이면) 하강 잇기 또는 끝 옅게 > 숨김 시각
  static Future<AutoTrackCandidate> _applyOne(
    AutoTrackCandidate candidate,
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
    StageTimeLimit timeLimit,
  ) async {
    final double fps = videoInfo.framesPerSecond;
    final int lastPointFrame = _toFrame(candidate.points.last.time, fps);
    final int? cutFrame = await SceneCutReader.findCutFrameOrNull(
      frameSource: frameSource,
      videoInfo: videoInfo,
      run: run,
      chunkTimeout: chunkTimeout,
      firstFrame: _toFrame(candidate.impactTime, fps),
      lastFrame: math.min(
        videoInfo.totalFrameCount - 1,
        lastPointFrame + (sceneCutSearchSecondsAfterLastPoint * fps).round(),
      ),
      timeLimit: timeLimit,
    );
    final Duration? visibleUntil = cutFrame == null
        ? null
        : Duration(microseconds: (cutFrame * 1e6 / fps).round());
    AutoTrackCandidate bridged = candidate;
    if (FlightGapCandidateBuilder.isRisingAtEnd(candidate) &&
        frameSource is SwingRegionSource) {
      bridged = await _bridgeOrFade(
        candidate,
        frameSource as SwingRegionSource,
        frameSource,
        videoInfo,
        run,
        chunkTimeout,
        timeLimit,
        cutFrame: cutFrame,
      );
    }
    if (visibleUntil == null) return bridged;
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'scene cut : impact=${candidate.impactTime.inMilliseconds}ms'
      ' cut frame=$cutFrame > hidden after',
    );
    return bridged.withFlightGapBridge(
      points: bridged.points,
      cameraMotion: bridged.cameraMotion,
      virtualSpans: bridged.virtualSpans,
      visibleUntil: visibleUntil,
    );
  }

  /// 하강 탐색 > 판정 채택이면 잇기, 아니면 끝 0.1초 옅게
  static Future<AutoTrackCandidate> _bridgeOrFade(
    AutoTrackCandidate candidate,
    SwingRegionSource regionSource,
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
    StageTimeLimit timeLimit, {
    required int? cutFrame,
  }) async {
    final SourceSize size = await run.guard(
      regionSource.readSourceSize(),
      chunkTimeout,
    );
    final TrajectoryPoint riseEnd = candidate.points.last;
    final List<TimedPixelPoint> descent = await FlightDescentReader.findDescent(
      regionSource: regionSource,
      sourceSize: size,
      videoInfo: videoInfo,
      run: run,
      chunkTimeout: chunkTimeout,
      riseEndFrame: _toFrame(riseEnd.time, videoInfo.framesPerSecond),
      riseEndX: riseEnd.position.dx * size.width,
      lastReadableFrame: cutFrame == null
          ? videoInfo.totalFrameCount - 1
          : cutFrame - 1,
      timeLimit: timeLimit,
    );
    if (descent.isEmpty) {
      _log(candidate, 'no descent > rise only fade');
      return FlightGapCandidateBuilder.withRiseOnlyFade(
        candidate,
        riseOnlyFadeDuration,
      );
    }
    return _bridgeDescent(
      candidate,
      <TrajectoryPoint>[
        for (final TimedPixelPoint point in descent)
          TrajectoryPoint(
            time: _toDuration(point.timeSeconds),
            position: Offset(point.x / size.width, point.y / size.height),
          ),
      ],
      frameSource,
      videoInfo,
      run,
      chunkTimeout,
      timeLimit,
      size: size,
      cutFrame: cutFrame,
    );
  }

  /// 하강 끝까지 카메라 움직임 다시 추정 > 기준 좌표로 투영 포물선 판정 > 채택이면 잇기, 아니면 끝 옅게
  static Future<AutoTrackCandidate> _bridgeDescent(
    AutoTrackCandidate candidate,
    List<TrajectoryPoint> descentPoints,
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
    StageTimeLimit timeLimit, {
    required SourceSize size,
    required int? cutFrame,
  }) async {
    // 장면을 못 읽으면 기존 카메라 움직임
    final CameraMotionTrack? motion =
        await CameraMotionStage.estimateOrNull(
          candidate: candidate.withFlightGapBridge(
            points: <TrajectoryPoint>[...candidate.points, ...descentPoints],
            cameraMotion: null,
            virtualSpans: const <TrajectoryVirtualSpan>[],
            visibleUntil: null,
          ),
          frameSource: frameSource,
          videoInfo: videoInfo,
          run: run,
          chunkTimeout: chunkTimeout,
        ) ??
        candidate.cameraMotion;
    timeLimit.throwIfExceeded();
    List<TimedPixelPoint> toReference(List<TrajectoryPoint> points) =>
        <TimedPixelPoint>[
          for (final TrajectoryPoint point in points)
            FlightGapCandidateBuilder.toReferencePixels(point, motion, size),
        ];
    final FlightGapBridge bridge = FlightGapBridger.bridge(
      // 임팩트 시각 점은 정지 공 자리라 비행 노출 중심과 반 프레임 어긋남 > 맞춤에서 제외
      risePoints: toReference(<TrajectoryPoint>[
        for (final TrajectoryPoint point in candidate.points)
          if (point.time > candidate.impactTime) point,
      ]),
      descentPoints: toReference(descentPoints),
      isSameScene:
          cutFrame == null ||
          cutFrame >
              _toFrame(descentPoints.last.time, videoInfo.framesPerSecond),
      frameLongSidePixels: math.max(size.width, size.height).toDouble(),
    );
    final String outcome =
        'descent=${descentPoints.length}'
        ' rms=${bridge.rmsPixels.toStringAsFixed(1)}'
        ' result=${bridge.rejection ?? 'bridged'}';
    if (!bridge.isTrusted) {
      _log(candidate, '$outcome > rise only fade');
      return FlightGapCandidateBuilder.withRiseOnlyFade(
        candidate,
        riseOnlyFadeDuration,
      );
    }
    _log(candidate, outcome);
    return FlightGapCandidateBuilder.withBridge(
      candidate,
      descentPoints,
      bridge.curve!,
      motion,
      size,
    );
  }

  static void _log(AutoTrackCandidate candidate, String outcome) =>
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'flight gap : impact=${candidate.impactTime.inMilliseconds}ms'
        ' rise=${candidate.points.length} $outcome',
      );

  static int _toFrame(Duration time, double fps) =>
      (time.inMicroseconds * fps / Duration.microsecondsPerSecond).round();

  static Duration _toDuration(double seconds) => Duration(
    microseconds: (seconds * Duration.microsecondsPerSecond).round(),
  );
}
