import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash_providers.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_progress_line_recorder.dart';
import 'package:ballpen_shot/features/home/application/analyzing_shot_marker.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';

/// 크래시 보고 시트 상태 2개: idle 띄울 것 없음, requested 띄울 차례 (홈 화면이 띄우고 markShown)
enum CrashReportPromptState { idle, requested }

final crashReportPromptProvider =
    NotifierProvider<CrashReportPromptNotifier, CrashReportPromptState>(
      CrashReportPromptNotifier.new,
    );

/// 크래시 보고 시트를 띄울지 판정
abstract final class CrashReportPromptPolicy {
  /// 같은 종료에 이미 답했으면 안 물음, 크래시·ANR 은 항상 물음,
  /// 메모리 부족·분석 중 끊김은 분석 중이었을 때만 물음 (백그라운드에서 시스템이 정리한 종료는 사용자가 겪은 문제가 아님)
  static bool shouldAsk({
    required PreviousRunCrash crash,
    required bool hasAnalyzingMarkerAtExit,
    required String? answeredFingerprint,
  }) {
    if (crash.fingerprint == answeredFingerprint) return false;
    return switch (crash.kind) {
      PreviousRunCrashKind.crash => true,
      PreviousRunCrashKind.memoryKill ||
      PreviousRunCrashKind.analysisInterrupted => hasAnalyzingMarkerAtExit,
    };
  }
}

/// 크래시 보고 시트: 직전 실행이 크래시로 끝났으면 이번 실행에서 한 번 묻고, 답하면 같은 종료는 다시 묻지 않음
/// [보고서 보내기]는 크래시 기록을 의견 보내기 진단에 붙임 (기기 밖 전송은 사용자가 메일 보내기를 누를 때만)
class CrashReportPromptNotifier extends Notifier<CrashReportPromptState> {
  static const String _logTag = 'crash report prompt';
  // preferences.json: 마지막으로 답한 종료의 지문 (사유 + 종료 시각)
  static const String answeredFingerprintPreferenceKey =
      'lastAnsweredCrashReportFingerprint';

  PreviousRunCrash? _pendingCrash;

  @override
  CrashReportPromptState build() {
    unawaited(_checkPreviousRun());
    return CrashReportPromptState.idle;
  }

  /// 시트를 띄웠음 (이번 실행에서는 다시 띄우지 않음)
  void markShown() => state = CrashReportPromptState.idle;

  /// [보고서 보내기]: 답 기록 > 크래시 기록을 진단에 붙임 (의견 보내기 화면은 홈 화면이 엶)
  Future<void> accept(Future<void> Function() openFeedback) async {
    final PreviousRunCrash? crash = _pendingCrash;
    if (crash == null) return;
    AppLogger.info(_logTag, 'accepted : reason=${crash.reasonName}');
    await _recordAnswered(crash);
    if (!ref.mounted) return;
    ref.read(previousRunCrashForReportProvider.notifier).attach(crash);
    try {
      await openFeedback();
    } finally {
      // 작성을 취소해도 다음 일반 문의에 이전 크래시가 첨부되지 않아야 한다.
      if (ref.mounted) ref.invalidate(previousRunCrashForReportProvider);
    }
  }

  /// [보내지 않기]: 답 기록만 (같은 종료는 다시 묻지 않음)
  Future<void> decline() async {
    final PreviousRunCrash? crash = _pendingCrash;
    if (crash == null) return;
    AppLogger.info(_logTag, 'declined : reason=${crash.reasonName}');
    await _recordAnswered(crash);
  }

  Future<void> _recordAnswered(PreviousRunCrash crash) => ref
      .read(appPreferenceStoreProvider)
      .writeString(answeredFingerprintPreferenceKey, crash.fingerprint);

  /// 끊긴 분석 기록에 넣을 영상 사양 (파일 이름·경로·촬영 시각은 담지 않음, #526)
  String? _describeVideo(String shotId) {
    final ShotVideoInfo? videoInfo = ref
        .read(shotLibraryProvider)
        .value
        ?.findShot(shotId)
        ?.videoInfo;
    if (videoInfo == null) return null;
    final double lengthSeconds =
        videoInfo.duration.inMilliseconds / Duration.millisecondsPerSecond;
    return 'video=${videoInfo.widthPixels}x${videoInfo.heightPixels}'
        ' fps=${videoInfo.framesPerSecond.round()}'
        ' lengthSeconds=${lengthSeconds.toStringAsFixed(1)}';
  }

  /// 직전 실행 크래시 확인 > 물을 조건이면 시트 요청
  Future<void> _checkPreviousRun() async {
    // 크래시 판정이 늦어도 이번 실행이 표식을 덮어쓰기 전에 직전 값 읽기
    final Future<String?> previousAnalyzingShotId = ref
        .read(analyzingShotMarkerProvider)
        .readPreviousAnalyzingShotId();
    // 진행 한 줄 기록 시작
    ref.read(analysisProgressLineRecorderProvider)?.describeVideo =
        _describeVideo;
    final PreviousRunCrash? crash = await ref.read(
      previousRunCrashProvider.future,
    );
    if (crash == null || !ref.mounted) return;
    final bool hasAnalyzingMarkerAtExit = await previousAnalyzingShotId != null;
    final String? answeredFingerprint = await ref
        .read(appPreferenceStoreProvider)
        .readString(answeredFingerprintPreferenceKey);
    if (!ref.mounted ||
        !CrashReportPromptPolicy.shouldAsk(
          crash: crash,
          hasAnalyzingMarkerAtExit: hasAnalyzingMarkerAtExit,
          answeredFingerprint: answeredFingerprint,
        )) {
      return;
    }
    AppLogger.info(_logTag, 'shown : reason=${crash.reasonName}');
    _pendingCrash = crash;
    state = CrashReportPromptState.requested;
  }
}
