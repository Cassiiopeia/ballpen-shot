import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/device/screen_awake_holder.dart';
import 'package:ballpen_shot/core/lifecycle/analysis_outside_app_provider.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_pause_provider.dart';
import 'package:ballpen_shot/core/lifecycle/analysis_continuation_changed_callback.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/home/application/analysis_continuation_platform.dart';
import 'package:ballpen_shot/features/home/application/background_analysis_coordinator.dart';
import 'package:ballpen_shot/features/home/data/method_channel_analysis_continuation_platform.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/core/l10n/device_localizations.dart';

/// 앱 밖 이어 가기를 쓸 수 있는 플랫폼인지 (Android, iOS)
final isAnalysisContinuationSupportedProvider = Provider<bool>(
  (Ref ref) =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS),
);

final analysisContinuationPlatformProvider =
    Provider<AnalysisContinuationPlatform>(
      (Ref ref) => MethodChannelAnalysisContinuationPlatform(),
    );

/// 앱이 켜져 있는 동안 유지 (홈 화면의 앱 밖 분석 연결이 구독)
final analysisContinuationSessionProvider =
    Provider<AnalysisContinuationSession>((Ref ref) {
      final AnalysisContinuationSession session = AnalysisContinuationSession(
        ref,
      );
      session._startListening();
      return session;
    });

/// 앱 밖 분석 (#152): 분석 묶음 동안 네이티브 이어 가기 시작·갱신·끝내기, 이어 갈 수 없으면 앱을 나갈 때 대기열 멈춤
/// 앱에 돌아오면 멈춘 샷부터 다시, 묶음이 앱 밖에서 끝나면 완료 알림(알림 권한 있을 때만), 알림의 취소 버튼은 모두 취소
/// 끝난 샷 결과는 대기열 > 보관함 저장 경로가 샷마다 저장(체크포인트), 방식이 바뀔 때마다 사유와 함께 알림 (#281)
class AnalysisContinuationSession {
  AnalysisContinuationSession(this._ref);

  static const String _logTag = 'analysis continuation';
  // 이어 가기를 끝낸 사유 (네이티브가 사유를 주지 않은 시스템 끝냄, 묶음 끝)
  static const String _systemEndedReason = 'systemEnded';
  static const String _batchEndedReason = 'batchEnded';

  final Ref _ref;
  AnalysisContinuationMode _mode = AnalysisContinuationMode.unavailable;
  AnalysisContinuationProgress _progress =
      AnalysisContinuationProgress.fromJobs(const <AnalysisJob>[]);
  bool _isStarting = false;
  // 이번 묶음·이번 앞 화면 동안 시작을 시도했는지 (못 이어 가는 경우 진행마다 다시 시도하지 않음)
  bool _hasAttemptedStart = false;
  bool _isAppInForeground = true;

  AnalysisContinuationPlatform get _platform =>
      _ref.read(analysisContinuationPlatformProvider);

  AnalysisQueueNotifier get _queue => _ref.read(analysisQueueProvider.notifier);

  /// 지금 이어 가기 방식 (시험·진단용)
  AnalysisContinuationMode get mode => _mode;

  /// 앱 상태 변화: 다시 앞으로 오면 멈춘 대기열 재개 > 이어 가기 다시 시작, 뒤로 가면 이어 갈 수 없을 때 멈춤
  /// inactive·hidden(제어 센터, 앱 전환 중)은 무시
  void handleAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _isAppInForeground = true;
        _hasAttemptedStart = false;
        if (_queue.isPaused) _queue.resume();
        _startIfNeeded();
        _syncScreenAwake();
      case AppLifecycleState.paused:
        _isAppInForeground = false;
        _queue.noteAppLeftForeground();
        if (_progress.hasActiveJob && !_mode.isRunning) _pauseQueue();
        _syncScreenAwake();
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        return;
    }
  }

  /// 알림 권한을 새로 받은 뒤 다시 시도 (Android 포그라운드 서비스는 알림 권한이 있어야 시작)
  void retryStart() {
    _hasAttemptedStart = false;
    _startIfNeeded();
  }

  void _startListening() {
    if (!_ref.read(isAnalysisContinuationSupportedProvider)) return;
    _progress = _readProgress(_ref.read(analysisQueueProvider));
    _ref.listen<List<AnalysisJob>>(
      analysisQueueProvider,
      (_, List<AnalysisJob> jobs) => _onProgressChanged(_readProgress(jobs)),
    );
    // 메모리 대기로 멈추거나 풀리면 알림 문구 갱신
    _ref.listen<bool>(
      isAnalysisQueuePausedProvider,
      (_, _) =>
          _onProgressChanged(_readProgress(_ref.read(analysisQueueProvider))),
    );
    final AnalysisContinuationPlatform platform = _platform;
    final StreamSubscription<AnalysisContinuationNativeEvent>
    eventSubscription = platform.events.listen(_onPlatformEvent);
    _ref.onDispose(() {
      unawaited(eventSubscription.cancel());
      if (_mode.isRunning) unawaited(platform.stop());
    });
    _startIfNeeded();
  }

  /// 대기열 진행 + 메모리 대기 멈춤
  AnalysisContinuationProgress _readProgress(List<AnalysisJob> jobs) =>
      AnalysisContinuationProgress.fromJobs(
        jobs,
        isPaused: _ref.read(isAnalysisQueuePausedProvider),
      );

  /// 진행 변화: 진행 중이면 갱신 또는 시작, 묶음이 끝나면 끝내기
  void _onProgressChanged(AnalysisContinuationProgress progress) {
    // 같은 % 는 알림을 다시 보내지 않음
    if (progress == _progress) return;
    final bool didHaveActiveJob = _progress.hasActiveJob;
    _progress = progress;
    _syncScreenAwake();
    if (progress.hasActiveJob) {
      if (_mode.isRunning) {
        unawaited(_platform.update(progress));
      } else {
        _startIfNeeded();
      }
      return;
    }
    if (didHaveActiveJob) {
      _hasAttemptedStart = false;
      unawaited(_finishBatch(progress));
    }
  }

  /// 시작 조건: 진행 중인 작업, 앱이 앞, 아직 이어 가지 않음, 시작 중·시도함 아님
  void _startIfNeeded() {
    if (!_progress.hasActiveJob ||
        !_isAppInForeground ||
        _mode.isRunning ||
        _isStarting ||
        _hasAttemptedStart) {
      return;
    }
    _hasAttemptedStart = true;
    unawaited(_startContinuation());
  }

  /// 네이티브 시작 > 기다리는 사이 바뀐 상태 반영 (묶음이 끝났으면 바로 끝냄, 앱이 뒤로 갔는데 못 이어 가면 멈춤)
  Future<void> _startContinuation() async {
    _isStarting = true;
    try {
      final AnalysisContinuationStartResult startResult = await _platform.start(
        _progress,
      );
      final AnalysisContinuationMode mode = startResult.mode;
      AppLogger.info(
        _logTag,
        'started : mode=${mode.name} reason=${startResult.unavailableReason}',
      );
      if (!_progress.hasActiveJob) {
        if (mode.isRunning) await _platform.stop();
        return;
      }
      _mode = mode;
      _notifyModeChanged(mode, startResult.unavailableReason);
      if (mode.isRunning) {
        await _platform.update(_progress);
      } else if (!_isAppInForeground) {
        _pauseQueue();
      }
    } finally {
      _isStarting = false;
    }
  }

  /// 묶음 끝: 이어 가기 끝내기 > 앱이 뒤에 있고 알림 권한이 있으면 완료 알림 (앞이면 분석 카드가 보여 줌)
  Future<void> _finishBatch(AnalysisContinuationProgress progress) async {
    final bool didRun = _mode.isRunning;
    _mode = AnalysisContinuationMode.unavailable;
    if (didRun) {
      _notifyModeChanged(_mode, _batchEndedReason);
      await _platform.stop();
    }
    if (_isAppInForeground || !progress.hasEndedJob) return;
    AppLogger.info(
      _logTag,
      'batch ended outside app : finished=${progress.finishedCount}'
      ' failed=${progress.failedCount}',
    );
    final AppLocalizations texts = lookupDeviceLocalizations();
    await _notifyIfPermitted(
      title: AnalysisContinuationTexts.toCompletionTitle(texts, progress),
      detail: AnalysisContinuationTexts.toCompletionDetail(texts, progress),
    );
  }

  /// 알림 권한이 있을 때만 로컬 알림 한 건
  Future<void> _notifyIfPermitted({
    required String title,
    String? detail,
  }) async {
    final AppPermissionStatus notificationStatus = await _ref
        .read(notificationAccessProvider)
        .readStatus();
    if (!notificationStatus.isGranted) return;
    await _platform.showNotification(title: title, detail: detail);
  }

  /// 네이티브 사건: 취소 버튼은 진행 중 분석 모두 취소, 이어 가기 끝남은 앱이 뒤에 있으면 멈춤
  /// 허락된 시간이 끝난 멈춤(iOS 16~25)과 서비스가 끝난 멈춤(Android)은 알림으로 알림 (iOS 26 이상은 시스템 진행 화면이 알림)
  void _onPlatformEvent(AnalysisContinuationNativeEvent event) {
    switch (event.type) {
      case AnalysisContinuationEvent.cancelRequested:
        _ref.read(backgroundAnalysisCoordinatorProvider).cancelAllAnalyses();
      case AnalysisContinuationEvent.continuationEnded:
        final bool needsPausedNotice =
            _mode == AnalysisContinuationMode.limited ||
            defaultTargetPlatform == TargetPlatform.android;
        _mode = AnalysisContinuationMode.unavailable;
        _notifyModeChanged(_mode, event.reason ?? _systemEndedReason);
        if (_isAppInForeground || !_progress.hasActiveJob) return;
        final AnalysisContinuationProgress pausedProgress = _progress;
        _pauseQueue();
        if (!needsPausedNotice) return;
        final AppLocalizations texts = lookupDeviceLocalizations();
        unawaited(
          _notifyIfPermitted(
            title: AnalysisContinuationTexts.toPausedTitle(
              texts,
              pausedProgress,
            ),
            detail: AnalysisContinuationTexts.toResumeOnOpenDetail(texts),
          ),
        );
    }
  }

  /// 방식 바뀜 > 화면 문구 값, 진단 받는 쪽 (진단은 현장 피드백 빌드만, 이어 가면 사유 없음)
  void _notifyModeChanged(
    AnalysisContinuationMode mode,
    String? unavailableReason,
  ) {
    // 화면 문구용: 끝까지 이어 가는 방식일 때만 "다른 앱을 써도 계속"
    _ref
        .read(isAnalysisContinuedOutsideAppProvider.notifier)
        .change(isContinued: mode == AnalysisContinuationMode.continued);
    _ref
        .read(analysisContinuationChangedCallbackProvider)
        ?.call(
          modeName: mode.name,
          unavailableReason: mode.isRunning ? null : unavailableReason,
        );
  }

  void _pauseQueue() {
    AppLogger.info(_logTag, 'queue paused outside app');
    _queue.pause();
    _syncScreenAwake();
  }

  /// 화면 켜 두기: 앱이 앞이고 분석이 돌 때만 (끝·멈춤·뒤로 가면 끔, 잠금으로 분석이 끊기는 것 방지)
  void _syncScreenAwake() {
    final bool shouldKeepScreenAwake =
        _isAppInForeground && _progress.hasActiveJob && !_queue.isPaused;
    unawaited(
      _ref
          .read(screenAwakeHolderProvider)
          .setNeeded(
            ScreenAwakeReason.analysis,
            isNeeded: shouldKeepScreenAwake,
          ),
    );
  }
}
