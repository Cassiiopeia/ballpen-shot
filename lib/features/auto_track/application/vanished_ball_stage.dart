import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/dense_range_reader.dart';
import 'package:ballpen_shot/features/auto_track/application/flight_dot_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/sound_analysis_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/coarse_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/dense_analyzer.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_analyzer.dart';

/// 사라진 공마다 임팩트 주변을 분석 해상도로 다시 읽어 발사 추적·물리 흐름 실행
/// 모든 타구를 원본 해상도 비행 점 추적으로 확인: 채택 경로가 있으면 그 관측 점, 없으면 근거 없는 초안을 버림
abstract final class VanishedBallStage {
  // 임팩트 앞에 읽는 시간 (초): 정지 구간과 흔들림 기준
  static const double leadSeconds = 0.7;
  // 진행률 중 이 단계의 시작 (발밑 영역 탐색의 끝)
  static const double progressStart = 0.35;

  static Future<List<ImpactCandidate>> analyze({
    required List<VanishedBall> balls,
    required SourceSize sourceSize,
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AnalysisSettings settings,
    required SoundAnalysis sound,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
    required Duration chunkTimeout,
  }) async {
    final List<ImpactCandidate> candidates = <ImpactCandidate>[];
    for (final (int position, VanishedBall ball) in balls.indexed) {
      double toProgress(double share) =>
          progressStart +
          (CameraMotionStage.progressStart - progressStart) *
              (position + share) /
              balls.length;
      run.report(AutoTrackStage.buildingTrajectory, toProgress(0));
      final DenseRange range = _rangeAround(ball, videoInfo, settings);
      final List<GrayFrame>? frames = await run.timeStage(
        'denseRead',
        () => DenseRangeReader.readOrNull(
          frameSource,
          range,
          videoInfo,
          run,
          diagnostics,
          chunkTimeout,
          (double share) =>
              run.report(AutoTrackStage.buildingTrajectory, toProgress(share)),
        ),
      );
      if (frames == null) continue;
      final ImpactCandidate analyzed = await run.timeStage(
        'denseAnalysis',
        () => tracedCompute(
          VanishedBallAnalyzer.analyze,
          VanishedBallAnalysisInput(
            ball: ball,
            sourceWidth: sourceSize.width,
            dense: DenseAnalysisInput(
              denseFrames: frames,
              range: range,
              referencePixels:
                  frames[ball.referenceFrame - range.firstFrameIndex].pixels,
              soundTransients: sound.soundTransients,
              hasMeaningfulSoundCandidate: sound.hasMeaningfulSoundCandidate,
              settings: settings,
              videoDurationSeconds: videoInfo.durationSeconds,
            ),
          ),
          workName: 'vanishedBall',
        ),
      );
      candidates.add(
        frameSource is! SwingRegionSource
            ? analyzed
            : await run.timeStage(
                'flightDots',
                () => _applyFlightDots(
                  analyzed,
                  ball,
                  frameSource as SwingRegionSource,
                  sourceSize,
                  videoInfo,
                  run,
                  chunkTimeout,
                ),
              ),
      );
    }
    return candidates;
  }

  /// 비행 점 경로 채택이면 관측 점 발사로 교체 (원본 해상도 관측이 초안·저해상도 점보다 정확)
  /// 채택 경로가 없으면 물리 초안은 공 관측 근거가 없어 버림 (틀린 선은 선 없음보다 나쁨, 관측 점 선은 유지)
  static Future<ImpactCandidate> _applyFlightDots(
    ImpactCandidate analyzed,
    VanishedBall ball,
    SwingRegionSource regionSource,
    SourceSize sourceSize,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
  ) async {
    final List<TimedScreenPoint> points = await FlightDotStage.track(
      ball: ball,
      regionSource: regionSource,
      sourceSize: sourceSize,
      videoInfo: videoInfo,
      run: run,
      chunkTimeout: chunkTimeout,
    );
    return points.isEmpty
        ? VanishedBallAnalyzer.withoutDraft(analyzed)
        : analyzed.withObservedFlightPoints(points);
  }

  /// 기준 프레임을 포함한 임팩트 앞부터 발사 궤적 창 뒤까지, 추적용 뒤쪽 프레임
  static DenseRange _rangeAround(
    VanishedBall ball,
    SwingVideoInfo videoInfo,
    AnalysisSettings settings,
  ) {
    final int lastOfVideo = videoInfo.totalFrameCount - 1;
    final int first = math.max(
      0,
      math.min(
        ball.referenceFrame,
        ball.departureFrame - (leadSeconds * settings.framesPerSecond).round(),
      ),
    );
    final int judgedFrames = math.max(
      settings.trackWindowFrames,
      settings.departureHoldFrames,
    );
    final int last = math.min(
      lastOfVideo,
      ball.departureFrame + judgedFrames + CoarseAnalyzer.rangeMarginFrames,
    );
    return DenseRange(
      firstFrameIndex: first,
      lastFrameIndex: last,
      trackingLastFrameIndex: math.min(
        lastOfVideo,
        last + settings.trackingTailFrames,
      ),
      departures: const [],
      startShiftX: 0,
      startShiftY: 0,
    );
  }
}
