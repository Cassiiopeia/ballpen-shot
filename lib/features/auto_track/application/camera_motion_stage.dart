import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_track_builder.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_scene_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_motion_chunk.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_motion_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_pose_linker.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';

/// 카메라 움직임 단계 (#135): 궤적이 있는 후보마다 임팩트 프레임 기준 카메라 움직임을 붙임
/// 구간: 임팩트 ~ 영상 끝(마지막 점 뒤 상한 있음, 선이 영상 끝까지 남음), 3프레임 간격 원본 해상도 > 묶음마다 isolate 추정 > 정규화 저장
/// 장면 읽기를 못 하는 소스, 읽기 실패, 정합 실패로 쓸 포즈가 없으면 그 후보는 화면 고정(null)
abstract final class CameraMotionStage {
  // 추정 간격 (프레임): 사이 시각은 보간 (실측: 3프레임은 매 프레임과 같은 정확도, 6프레임은 줌 급변에서 무너짐)
  static const int frameStride = 3;
  // 한 번에 읽어 isolate로 넘기는 프레임 수 (원본 해상도 메모리 상한)
  static const int chunkFrameCount = 4;
  // 마지막 점 뒤로 따라가는 상한 (긴 영상의 분석 시간 상한, 그 뒤는 화면 고정)
  static const Duration maximumTailDuration = Duration(seconds: 20);
  // 진행률 중 이 단계의 구간 (앞 단계는 시작까지만 보고, 뒤는 비행 잇기·착지)
  static const double progressStart = 0.8;
  static const double progressEnd = 0.89;
  static const String _stageName = 'cameraMotion';

  /// 결과의 궤적 있는 후보에 카메라 움직임 붙이기 (소스가 장면을 못 읽으면 그대로)
  static Future<AutoTrackResult> attach({
    required AutoTrackResult trackedResult,
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required Duration chunkTimeout,
  }) async {
    if (frameSource is! SwingSceneSource) return trackedResult;
    final SwingSceneSource sceneSource = frameSource as SwingSceneSource;
    final int trackedCount = <AutoTrackCandidate>[
      ...trackedResult.confirmedShots,
      ...trackedResult.possibleShots,
    ].where(_hasTrack).length;
    int doneCount = 0;
    // 후보 순번 + 후보 안 묶음 비율 > 전체 진행률 (progressStart..progressEnd)
    void reportShare(double candidateShare) => run.report(
      AutoTrackStage.buildingTrajectory,
      progressStart +
          (progressEnd - progressStart) *
              (doneCount + candidateShare) /
              math.max(1, trackedCount),
    );
    Future<List<AutoTrackCandidate>> attachAll(
      List<AutoTrackCandidate> candidates,
    ) async => <AutoTrackCandidate>[
      for (final AutoTrackCandidate candidate in candidates)
        if (!_hasTrack(candidate))
          candidate
        else
          candidate.withCameraMotion(
            await run.timeStage(_stageName, () async {
              reportShare(0);
              final CameraMotionTrack? track = await _estimateOrNull(
                sceneSource,
                candidate,
                videoInfo,
                run,
                chunkTimeout,
                reportShare,
              );
              doneCount++;
              return track;
            }),
          ),
    ];
    return AutoTrackResult(
      confirmedShots: await attachAll(trackedResult.confirmedShots),
      possibleShots: await attachAll(trackedResult.possibleShots),
      framesPerSecond: trackedResult.framesPerSecond,
      stageMilliseconds: trackedResult.stageMilliseconds,
      videoDurationSeconds: trackedResult.videoDurationSeconds,
    );
  }

  /// 후보 하나 다시 추정 (점이 늘어난 후보, #177 끊긴 비행 잇기). 장면을 못 읽는 소스·실패는 null
  static Future<CameraMotionTrack?> estimateOrNull({
    required AutoTrackCandidate candidate,
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required Duration chunkTimeout,
  }) async {
    if (frameSource is! SwingSceneSource) return null;
    return run.timeStage(
      _stageName,
      () => _estimateOrNull(
        frameSource as SwingSceneSource,
        candidate,
        videoInfo,
        run,
        chunkTimeout,
        (double _) {},
      ),
    );
  }

  /// 궤적 점이 2개 이상이라 카메라 움직임을 붙일 후보인지
  static bool _hasTrack(AutoTrackCandidate candidate) =>
      candidate.points.length >= 2;

  /// 후보 하나 추정 (취소는 그대로 전달, 그 밖의 실패는 null = 화면 고정)
  static Future<CameraMotionTrack?> _estimateOrNull(
    SwingSceneSource source,
    AutoTrackCandidate candidate,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
    ValueChanged<double> onCandidateProgress,
  ) async {
    try {
      return await _estimate(
        source,
        candidate,
        videoInfo,
        run,
        chunkTimeout,
        onCandidateProgress,
      );
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(
        autoTrackAnalyzeLogTag,
        'camera motion skipped : read failed',
        error: error,
      );
      return null;
    }
  }

  /// 기준 프레임 읽기 > 구간 프레임을 묶음으로 읽어 이어서 추정(묶음마다 진행 보고) > 멈추면 거기까지
  static Future<CameraMotionTrack?> _estimate(
    SwingSceneSource source,
    AutoTrackCandidate candidate,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
    ValueChanged<double> onCandidateProgress,
  ) async {
    final double fps = videoInfo.framesPerSecond;
    final int referenceIndex = _toFrameIndex(candidate.impactTime, fps);
    final int lastIndex = _toLastFrameIndex(candidate, videoInfo);
    GrayFrame reference = (await run.guard(
      source.readSceneFrames(<int>[referenceIndex], videoInfo),
      chunkTimeout,
    )).single;
    final int frameWidth = reference.width, frameHeight = reference.height;
    // 맞춤 기준 포즈 (임팩트 기준 > 맞춤 기준, 겹침이 줄면 묶음 안에서 바뀜)
    CameraPose referencePose = CameraMotionEstimator.identityPose;
    final List<TimedCameraPose> poses = <TimedCameraPose>[];
    CameraPose estimatorPose = CameraMotionEstimator.identityPose;
    CameraPoseLinkState linkState = CameraPoseLinker.initialState;
    int failureCount = 0;
    bool isStopped = false;
    CameraMatchedFrame? lastGood;
    for (
      int chunkStart = referenceIndex + frameStride;
      chunkStart <= lastIndex && !isStopped;
      chunkStart += frameStride * chunkFrameCount
    ) {
      final List<int> chunkIndices = _toChunkIndices(chunkStart, lastIndex);
      onCandidateProgress(
        (chunkStart - referenceIndex) / math.max(1, lastIndex - referenceIndex),
      );
      final List<GrayFrame> frames = await run.guard(
        source.readSceneFrames(chunkIndices, videoInfo),
        chunkTimeout,
      );
      final CameraMotionChunkOutput output = await tracedCompute(
        CameraMotionChunk.estimate,
        CameraMotionChunkInput(
          reference: reference,
          referencePose: referencePose,
          estimatorPose: estimatorPose,
          linkState: linkState,
          failureCount: failureCount,
          frames: frames,
          lastGood: lastGood,
        ),
        workName: 'cameraMotion',
      );
      run.throwIfCancelled();
      for (final (int position, CameraPose? pose) in output.poses.indexed) {
        if (pose == null) continue;
        poses.add((time: _toTime(chunkIndices[position], fps), pose: pose));
      }
      reference = output.reference;
      referencePose = output.referencePose;
      estimatorPose = output.estimatorPose;
      linkState = output.linkState;
      failureCount = output.failureCount;
      isStopped = output.isStopped;
      lastGood = output.lastGood;
    }
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'camera motion : frames $referenceIndex..$lastIndex'
      ' kept=${poses.length} stopped=$isStopped'
      ' farReplaced=${linkState.isFarReplaced}'
      ' groundReplaced=${linkState.isGroundReplaced}',
    );
    return CameraMotionTrackBuilder.build(
      referenceTime: _toTime(referenceIndex, fps),
      poses: poses,
      frameWidth: frameWidth,
      frameHeight: frameHeight,
    );
  }

  /// 추정 끝 프레임: 마지막 점 + 상한 (영상 끝까지)
  static int _toLastFrameIndex(
    AutoTrackCandidate candidate,
    SwingVideoInfo videoInfo,
  ) => math.min(
    videoInfo.totalFrameCount - 1,
    _toFrameIndex(
      candidate.points.last.time + maximumTailDuration,
      videoInfo.framesPerSecond,
    ),
  );

  /// 묶음 시작 프레임 > 간격마다 읽을 프레임 (마지막 프레임까지, 묶음 크기 상한)
  static List<int> _toChunkIndices(int chunkStart, int lastIndex) => <int>[
    for (
      int frameIndex = chunkStart;
      frameIndex <= lastIndex &&
          frameIndex < chunkStart + frameStride * chunkFrameCount;
      frameIndex += frameStride
    )
      frameIndex,
  ];

  static int _toFrameIndex(Duration time, double fps) =>
      (time.inMicroseconds * fps / Duration.microsecondsPerSecond).round();

  static Duration _toTime(int frameIndex, double fps) => Duration(
    microseconds: (frameIndex * Duration.microsecondsPerSecond / fps).round(),
  );
}
