import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_e2e_inputs.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulating_auto_track_service.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 편집 화면에 올릴 준비가 끝난 영상: 컨트롤러(소유권은 받는 쪽) + 편집 대상
typedef DevOpenedVideo = ({
  VideoPlayerController controller,
  EditorSession session,
});

/// 상태별 예시 샷 종류 (표시 이름은 화면에서 붙임)
enum DevExampleShotKind { analyzing, finished, notFound, failed, pendingApply }

final devE2eActionsProvider = Provider<DevE2eActions>(
  (Ref ref) => DevE2eActions(ref),
);

/// E2E 준비 동작: 입력 영상 열기, 보관함 비우기, 상태별 예시 샷 채우기
/// 결과 문구는 화면에 한 줄로 보여 줌
class DevE2eActions {
  const DevE2eActions(this._ref);

  // 로그 접두사
  static const String _logTag = 'dev e2e';
  // 예시 샷의 자동 분석 기록에 쓰는 값
  static const int _exampleFlightCount = 2;
  static const int _exampleFlightFirstImpactSeconds = 2;
  // 적용 대기 예시 타구의 타격 시각: 저장 궤적과 달라야 적용 대기로 보임
  static const int _examplePendingImpactSeconds = 5;

  final Ref _ref;

  /// 입력 영상 열기: 샷으로 저장 > 분석 예약 > 편집 대상 (열 수 없으면 null)
  Future<DevOpenedVideo?> openInputVideo(File videoFile) async {
    const SwingVideoPicker picker = SwingVideoPicker();
    final SwingVideoPickResult pickResult = await picker.openVideoFile(
      videoFile.path,
    );
    final VideoPlayerController? controller = pickResult.controller;
    if (controller == null) return null;
    final BackgroundAnalysisCoordinator coordinator = _ref.read(
      backgroundAnalysisCoordinatorProvider,
    );
    final Shot? shot = await coordinator.importVideo(
      sourceVideoPath: videoFile.path,
      videoAspectRatio: controller.value.aspectRatio,
      shouldRunNext: true,
    );
    final EditorSession session = shot == null
        ? EditorSession.newVideo(sourceVideoPath: videoFile.path)
        : EditorSession.savedShot(
            shot,
            savedVideoPath: _ref
                .read(shotLibraryProvider)
                .value
                ?.resolveFilePath(shot.videoRelativePath),
            analysisLink: coordinator.createEditorLink(shot.id),
          );
    AppLogger.info(_logTag, 'input video opened : isSavedShot=${shot != null}');
    return (controller: controller, session: session);
  }

  /// 보관함 비우기: 모든 샷 삭제 > 최근 삭제 비우기 > 끝난 분석 현황 지우기 > 지운 샷 수
  Future<int> clearLibrary() async {
    final List<Shot> shots =
        _ref.read(shotLibraryProvider).value?.shots ?? const <Shot>[];
    final ShotLibraryNotifier library = _ref.read(shotLibraryProvider.notifier);
    await library.deleteShots(<String>{for (final Shot shot in shots) shot.id});
    // 시험용 비우기는 최근 삭제까지 지움
    await library.emptyTrash();
    _ref.read(analysisQueueProvider.notifier).dismissAllFinished();
    AppLogger.info(_logTag, 'library cleared : count=${shots.length}');
    return shots.length;
  }

  /// 상태별 예시 샷 5개 채우기: 입력 영상 첫 번째를 복사해 만들고 분석 기록만 상태별로 지정
  /// 입력 영상이 없으면 만들지 않고 false
  Future<bool> fillExampleShots() async {
    final List<File> inputFiles = await _ref.read(
      devE2eInputFilesProvider.future,
    );
    if (inputFiles.isEmpty) return false;
    final ShotLibraryNotifier library = _ref.read(shotLibraryProvider.notifier);
    final double aspectRatio =
        await const SwingVideoPicker().readVideoAspectRatio(
          inputFiles.first.path,
        ) ??
        Shot.defaultVideoAspectRatio;
    final List<BallFlight> exampleFlights = _buildExampleFlights();
    for (final DevExampleShotKind kind in DevExampleShotKind.values) {
      final Shot? shot = await library.createAnalyzingShot(
        sourceVideoPath: inputFiles.first.path,
        videoAspectRatio: aspectRatio,
        content: EditorSession.newVideo().content,
      );
      if (shot == null) continue;
      await library.updateShot(
        'dev example',
        shot.id,
        (Shot latestShot, DateTime now) =>
            _toExampleShot(latestShot, kind, exampleFlights, now),
      );
    }
    AppLogger.info(_logTag, 'example shots filled');
    return true;
  }

  /// 분석 결과 강제 값 지정 (0이면 해제)
  void setForcedResult({required int flightCount, int? impactSeconds}) {
    _ref
        .read(devSimulationProvider.notifier)
        .update(
          (DevSimulation current) => current.copyWith(
            forcedFlightCount: flightCount,
            forcedImpactSeconds: impactSeconds,
          ),
        );
  }

  List<BallFlight> _buildExampleFlights({
    int firstImpactSeconds = _exampleFlightFirstImpactSeconds,
  }) {
    return AutoTrackFlightMapper.toFlights(
      DevSimulatingAutoTrackService.buildForcedResult(
        flightCount: _exampleFlightCount,
        firstImpactSeconds: firstImpactSeconds,
      ).confirmedShots,
    );
  }

  /// 종류별 분석 기록: 분석 중(pending), 완료(궤적 반영), 못 찾음(0개), 실패(시간 초과), 적용 대기(궤적 있음 + 대기 타구)
  Shot _toExampleShot(
    Shot shot,
    DevExampleShotKind kind,
    List<BallFlight> exampleFlights,
    DateTime now,
  ) {
    final ShotContent contentWithFlights = shot.content.copyWith(
      flights: exampleFlights,
    );
    return switch (kind) {
      DevExampleShotKind.analyzing => shot,
      DevExampleShotKind.finished => shot.copyWith(
        content: contentWithFlights,
        analysis: () => ShotAnalysis(
          status: ShotAnalysisStatus.finished,
          attemptCount: 1,
          confirmedShotCount: exampleFlights.length,
          completedAt: now,
        ),
      ),
      DevExampleShotKind.notFound => shot.copyWith(
        analysis: () => ShotAnalysis(
          status: ShotAnalysisStatus.finished,
          attemptCount: 1,
          completedAt: now,
        ),
      ),
      DevExampleShotKind.failed => shot.copyWith(
        analysis: () => ShotAnalysis(
          status: ShotAnalysisStatus.failed,
          attemptCount: 1,
          completedAt: now,
          failureReasonName: FailureReason.timeout.name,
        ),
      ),
      DevExampleShotKind.pendingApply => shot.copyWith(
        content: contentWithFlights,
        analysis: () => ShotAnalysis(
          status: ShotAnalysisStatus.finished,
          attemptCount: 1,
          confirmedShotCount: exampleFlights.length,
          completedAt: now,
          pendingFlights: _buildExampleFlights(
            firstImpactSeconds: _examplePendingImpactSeconds,
          ),
        ),
      ),
    };
  }
}
