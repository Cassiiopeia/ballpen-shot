import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result_builder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_gap_bridge_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_landing_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';

/// 궤적 조립: 결과 조립 > 카메라 움직임 > 끊긴 비행 잇기 > 착지 외삽
abstract final class TrajectoryAssemblyStage {
  /// 궤적 조립: 결과 조립 > 카메라 움직임 > 끊긴 비행 잇기 > 착지 외삽
  static Future<AutoTrackResult> build({
    required List<ImpactCandidate> candidates,
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration chunkTimeout,
  }) async {
    // 궤적 있는 후보에 임팩트 프레임 기준 카메라 움직임 붙이기 (#135)
    final AutoTrackResult motionResult = await CameraMotionStage.attach(
      trackedResult: AutoTrackResultBuilder.build(
        candidates,
        videoInfo,
        run.stageMilliseconds,
        diagnostics,
      ),
      frameSource: frameSource,
      videoInfo: videoInfo,
      run: run,
      chunkTimeout: chunkTimeout,
    );
    // 장면 컷 뒤 숨김 + 시야 밖으로 나간 공을 하강과 잇기 (#177, 메모리 부족 재시도면 건너뜀 #281)
    final AutoTrackResult bridgedResult = run.isLowMemoryRetry
        ? _skipOptionalStage(motionResult, 'flightGapBridge')
        : await FlightGapBridgeStage.apply(
            trackedResult: motionResult,
            frameSource: frameSource,
            videoInfo: videoInfo,
            run: run,
            chunkTimeout: chunkTimeout,
          );
    // 관측이 끝난 뒤 정점·하강·착지를 원근 비행 맞춤으로 잇기 (#249)
    return FlightLandingStage.apply(
      trackedResult: bridgedResult,
      videoInfo: videoInfo,
      run: run,
    );
  }

  /// 선택 단계 건너뜀 기록 > 결과 그대로
  static AutoTrackResult _skipOptionalStage(
    AutoTrackResult trackedResult,
    String stageName,
  ) {
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'optional stage skipped : stage=$stageName reason=lowMemoryRetry',
    );
    return trackedResult;
  }
}
