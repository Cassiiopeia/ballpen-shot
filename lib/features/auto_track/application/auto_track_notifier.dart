import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/analysis_failure_callback.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_accuracy_mode_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_progress.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_speed_record_provider.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/application/swing_sources_provider.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_trace.dart';
import 'package:ballpen_shot/features/auto_track/data/onnx_ball_model_runtime.dart';

// 소스 공장은 별도 파일, 기존 import 경로(이 파일)로도 쓰게 다시 내보냄
export 'swing_sources_provider.dart';

/// 자동 감지를 쓸 수 있는 환경인지 (웹은 프레임·오디오 추출 미지원)
final isAutoTrackSupportedProvider = Provider<bool>((Ref ref) => !kIsWeb);

/// 학습 모델 경로 사용 단일 판정: 웹 아님(ONNX 실행기 없음) + 공 찾는 방법이 학습 모델 (#181)
final isBallModelEnabledProvider = Provider<bool>(
  (Ref ref) =>
      ref.watch(isAutoTrackSupportedProvider) &&
      ref.watch(analysisMethodSettingsProvider).isBallModelUsed,
);

/// 기본 분석 서비스 (개발 도구 대역이 감쌀 때도 같은 구성)
/// 기기별 메모리 예산 연결 (#223): 분석 속도 값만 (판정 결과 불변)
AutoTrackService createDefaultAutoTrackService(Ref ref) => AutoTrackService(
  ballModelRuntime: ref.watch(isBallModelEnabledProvider)
      ? OnnxBallModelRuntime.shared
      : null,
  methodSettings: ref.watch(analysisMethodSettingsProvider),
  memoryBudgetController: MemoryBudgetController.shared,
);

final autoTrackServiceProvider = Provider<AutoTrackService>(
  createDefaultAutoTrackService,
);

final autoTrackProvider =
    NotifierProvider.autoDispose<AutoTrackNotifier, AutoTrackState>(
      AutoTrackNotifier.new,
    );

/// 자동 감지 진행 관리: 시작·취소·다시 분석, 결과를 확인된 타구와 후보로 상태에 반영, 적용 표시
/// 고른 타격 순간 분석 (#313): 그 앞뒤만 편집 화면 안에서, 앞선 후보는 그대로 두고 결과 타구를 덧붙임
class AutoTrackNotifier extends Notifier<AutoTrackState> {
  // 알림 한 줄을 보여 주는 시간
  static const Duration noticeDuration = Duration(milliseconds: 2500);

  // 로그 접두사
  static const String _logTag = 'auto track run';

  String? _videoPath;
  AutoTrackRun? _run;
  Timer? _noticeTimer;

  @override
  AutoTrackState build() {
    ref.onDispose(() {
      _run?.cancel();
      _noticeTimer?.cancel();
    });
    return const AutoTrackState();
  }

  /// 분석 시작 (진행 중이던 분석은 취소). 지원하지 않는 환경이면 아무것도 하지 않음
  Future<void> start(String videoPath) => _start(videoPath);

  /// 고른 타격 순간 앞뒤만 분석 (#313, 분석할 영상이 지정돼 있을 때만)
  Future<void> startAtPickedImpact(Duration pickedImpactTime) async {
    final String? videoPath = _videoPath;
    if (videoPath == null) return;
    await _start(videoPath, pickedImpactTime: pickedImpactTime);
  }

  /// 화면 안 분석 실행: 진행률·초안 타구를 상태에 반영 (지금 실행일 때만)
  AutoTrackRun _createRun({required bool shouldShowDraftShots}) {
    late final AutoTrackRun run;
    run = AutoTrackRun(
      onProgress: (AutoTrackStage stage, double progress) {
        if (identical(_run, run)) {
          state = state.copyWith(
            progress: state.progress.advancedTo(stage, progress),
          );
        }
      },
      onDraftShot: (AutoTrackCandidate draftShot) {
        if (shouldShowDraftShots && identical(_run, run)) {
          state = state.copyWith(
            draftShots: <AutoTrackCandidate>[...state.draftShots, draftShot],
          );
        }
      },
    );
    return run;
  }

  /// 분석 실행: 진행 표시 > 결과·실패 반영 (고른 타격 순간이면 실패도 못 찾음으로 > 점 찍기로 이어짐)
  Future<void> _start(String videoPath, {Duration? pickedImpactTime}) async {
    if (!ref.read(isAutoTrackSupportedProvider)) return;
    _videoPath = videoPath;
    _run?.cancel();
    _noticeTimer?.cancel();
    final AutoTrackRun run = _createRun(
      shouldShowDraftShots: pickedImpactTime == null,
    );
    _run = run;
    AppLogger.info(
      _logTag,
      'started : ${LogValueSanitizer.describeVideoFile(videoPath)}'
      '${pickedImpactTime == null ? '' : ' picked=${pickedImpactTime.inMilliseconds}ms'}',
    );
    state = _analyzingState(pickedImpactTime);
    try {
      final SwingSources sources = ref.read(swingSourcesFactoryProvider)(
        videoPath,
      );
      final AutoTrackService service = ref.read(autoTrackServiceProvider);
      final AutoTrackResult autoTrackResult = await service.analyze(
        frameSource: sources.frameSource,
        audioSource: sources.audioSource,
        run: run,
        videoFileName: LogValueSanitizer.fileNameOf(videoPath),
        pickedImpactTime: pickedImpactTime,
      );
      if (run.isCancelled || !identical(_run, run)) return;
      // 기기 속도 기록은 영상 전체 분석만 (고른 순간 분석은 창 하나라 짧음)
      if (pickedImpactTime == null) {
        unawaited(
          ref
              .read(analysisSpeedRecordProvider.notifier)
              .recordFinishedAnalysis(service, autoTrackResult),
        );
        _showResult(autoTrackResult);
      } else {
        _showPickedResult(autoTrackResult);
      }
    } on AutoTrackCancelledException {
      // 취소는 조용히 끝냄 (기록만)
      AppLogger.info(_logTag, 'cancelled');
    } catch (error) {
      if (run.isCancelled || !identical(_run, run)) return;
      final FailureReason reason = AutoTrackFailureClassifier.classify(error);
      AppLogger.error(_logTag, 'failed : reason=${reason.name}', error: error);
      if (pickedImpactTime != null) {
        _finishWithNotice(AutoTrackNotice.notFound);
        return;
      }
      _showFailure(reason);
      ref
          .read(analysisFailureCallbackProvider)
          ?.call(
            videoPath: videoPath,
            trigger: 'editorAnalysisFailed',
            failureReasonName: reason.name,
            error: error,
          );
    }
  }

  /// 이미 끝난 결과를 그대로 반영 (분석 대기열 결과 > 다시 분석하지 않음)
  void useFinishedResult(String videoPath, AutoTrackResult autoTrackResult) {
    if (!ref.read(isAutoTrackSupportedProvider)) return;
    _videoPath = videoPath;
    _run?.cancel();
    _noticeTimer?.cancel();
    // 분석 중 표시에서 넘어온 결과는 중간에 idle 을 거치지 않음 (초안 정리가 취소로 보지 않게, #314)
    state = AutoTrackState(
      status: state.status == AutoTrackStatus.analyzing
          ? AutoTrackStatus.analyzing
          : AutoTrackStatus.idle,
      canAnalyze: true,
    );
    _showResult(autoTrackResult);
  }

  /// 분석 시작 상태 (고른 타격 순간이면 앞선 자동 분석의 후보·추적 기록은 그대로)
  AutoTrackState _analyzingState(Duration? pickedImpactTime) {
    final bool isPicked = pickedImpactTime != null;
    return AutoTrackState(
      status: AutoTrackStatus.analyzing,
      progress: AnalysisProgress.startedNow(),
      canAnalyze: true,
      possibleShots: isPicked
          ? state.possibleShots
          : const <AutoTrackCandidate>[],
      flightTraces: isPicked ? state.flightTraces : const <FlightTrace>[],
      pickedImpactTime: pickedImpactTime,
    );
  }

  /// 분석 끝 알림 지우기 (치는 순간 지정 안내가 같은 내용을 대신할 때)
  void clearNotice() {
    _noticeTimer?.cancel();
    if (state.notice != AutoTrackNotice.none) {
      state = state.copyWith(notice: AutoTrackNotice.none);
    }
  }

  /// 화면 밖(분석 대기열) 분석의 대기·진행 표시 (화면 안에서 돌던 분석은 취소)
  /// waitingAheadCount가 있으면 아직 시작 전
  void showExternalProgress(
    AnalysisProgress progress, {
    int? waitingAheadCount,
    int remainingJobCount = 0,
    List<AutoTrackCandidate> draftShots = const <AutoTrackCandidate>[],
  }) {
    if (!ref.read(isAutoTrackSupportedProvider)) return;
    _run?.cancel();
    _noticeTimer?.cancel();
    state = state.copyWith(
      status: AutoTrackStatus.analyzing,
      progress: progress,
      waitingAheadCount: () => waitingAheadCount,
      remainingJobCount: remainingJobCount,
      draftShots: draftShots,
      confirmedShots: const <AutoTrackCandidate>[],
      notice: AutoTrackNotice.none,
      pickedImpactTime: () => null,
    );
  }

  /// 화면 밖 분석이 실패함: 진행 표시를 내리고 실패 사유 표시 (사유를 모르면 unknown)
  void showExternalFailure(FailureReason? reason) =>
      _showFailure(reason ?? FailureReason.unknown);

  /// 실패 표시 닫기
  void dismissFailure() {
    if (state.status != AutoTrackStatus.failed) return;
    state = state.copyWith(status: AutoTrackStatus.idle);
  }

  /// 분석 대상만 지정 (자동 시작 없이 분석 버튼 노출)
  void prepare(String videoPath) {
    if (!ref.read(isAutoTrackSupportedProvider)) return;
    _videoPath = videoPath;
    state = state.copyWith(canAnalyze: true);
  }

  /// 같은 영상 다시 분석
  Future<void> restart() async {
    final String? videoPath = _videoPath;
    if (videoPath != null) await start(videoPath);
  }

  /// 분석 취소: 화면은 바로 평소 상태로, 진행 중이던 읽기는 버림
  void cancel() {
    if (_run != null) AppLogger.info(_logTag, 'cancel requested');
    _run?.cancel();
    state = state.copyWith(
      status: AutoTrackStatus.idle,
      confirmedShots: const <AutoTrackCandidate>[],
    );
  }

  /// 확인된 타구를 편집기에 올린 뒤 호출: 적용 대기 해제 + 알림 (고른 타격 순간이면 찾은 점 수)
  void markApplied() {
    if (state.pickedImpactTime != null) {
      _finishWithNotice(
        AutoTrackNotice.pickedPointsFound,
        noticeCount: state.confirmedShots.first.points.length,
      );
      return;
    }
    _finishWithNotice(
      AutoTrackNotice.shotsApplied,
      noticeCount: state.confirmedShots.length,
    );
  }

  /// 일부만 답한 뒤: 아직 묻지 않은 확인된 타구만 남김 (적용 대기 유지)
  void keepConfirmed(List<AutoTrackCandidate> remainingShots) {
    state = state.copyWith(confirmedShots: remainingShots);
  }

  /// 확인된 타구를 적용하지 않고 닫음
  void dismiss() {
    state = state.copyWith(
      status: AutoTrackStatus.idle,
      confirmedShots: const <AutoTrackCandidate>[],
    );
  }

  /// 후보 선택 (null이면 선택 해제)
  void selectPossible(int? possibleIndex) {
    state = state.copyWith(selectedPossibleIndex: () => possibleIndex);
  }

  /// 선택한 후보로 궤적을 만든 뒤 호출: 후보 목록에서 제거
  void removeSelectedPossible() {
    final int? possibleIndex = state.selectedPossibleIndex;
    if (possibleIndex == null) return;
    state = state.copyWith(
      possibleShots: List<AutoTrackCandidate>.of(state.possibleShots)
        ..removeAt(possibleIndex),
      selectedPossibleIndex: () => null,
    );
  }

  /// 결과 > 상태: 추적 기록 보관, 확인된 타구가 있으면 적용 대기, 후보만 있으면 표시 알림, 없으면 못 찾음 알림
  void _showResult(AutoTrackResult autoTrackResult) {
    AppLogger.info(
      _logTag,
      'finished : confirmed=${autoTrackResult.confirmedShots.length}'
      ' possible=${autoTrackResult.possibleShots.length}',
    );
    state = state.copyWith(
      possibleShots: autoTrackResult.possibleShots,
      flightTraces: <FlightTrace>[
        for (final AutoTrackCandidate candidate in <AutoTrackCandidate>[
          ...autoTrackResult.confirmedShots,
          ...autoTrackResult.possibleShots,
        ])
          ?candidate.flightTrace,
      ],
    );
    if (autoTrackResult.confirmedShots.isNotEmpty) {
      state = state.copyWith(
        status: AutoTrackStatus.awaitingApply,
        confirmedShots: autoTrackResult.confirmedShots,
      );
    } else if (autoTrackResult.possibleShots.isNotEmpty) {
      _finishWithNotice(
        AutoTrackNotice.possiblesMarked,
        noticeCount: autoTrackResult.possibleShots.length,
      );
    } else {
      _finishWithNotice(AutoTrackNotice.notFound);
    }
  }

  /// 고른 타격 순간 결과 > 상태: 확인된 타구(없으면 그 창 후보를 사용자 지정으로 확인)는 적용 대기, 둘 다 없으면 못 찾음
  /// 앞선 자동 분석의 후보는 그대로, 추적 기록은 덧붙임
  void _showPickedResult(AutoTrackResult autoTrackResult) {
    final List<AutoTrackCandidate> pickedShots =
        autoTrackResult.confirmedShots.isNotEmpty
        ? autoTrackResult.confirmedShots
        : autoTrackResult.possibleShots;
    AppLogger.info(
      _logTag,
      'picked finished : confirmed=${autoTrackResult.confirmedShots.length}'
      ' possible=${autoTrackResult.possibleShots.length}',
    );
    state = state.copyWith(
      flightTraces: <FlightTrace>[
        ...state.flightTraces,
        for (final AutoTrackCandidate candidate in pickedShots)
          ?candidate.flightTrace,
      ],
    );
    if (pickedShots.isEmpty) {
      _finishWithNotice(AutoTrackNotice.notFound);
      return;
    }
    state = state.copyWith(
      status: AutoTrackStatus.awaitingApply,
      confirmedShots: pickedShots,
    );
  }

  /// 실패: 다시 분석하거나 닫을 때까지 사유 표시 유지
  void _showFailure(FailureReason reason) {
    _noticeTimer?.cancel();
    state = state.copyWith(
      status: AutoTrackStatus.failed,
      failureReason: () => reason,
      confirmedShots: const <AutoTrackCandidate>[],
      notice: AutoTrackNotice.none,
    );
  }

  void _finishWithNotice(AutoTrackNotice notice, {int noticeCount = 0}) {
    _noticeTimer?.cancel();
    state = state.copyWith(
      status: AutoTrackStatus.idle,
      confirmedShots: const <AutoTrackCandidate>[],
      notice: notice,
      noticeCount: noticeCount,
    );
    _noticeTimer = Timer(noticeDuration, () {
      state = state.copyWith(notice: AutoTrackNotice.none);
    });
  }
}
