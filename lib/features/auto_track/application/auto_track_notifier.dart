import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/auto_track/data/pro_video_editor_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';

/// 영상 파일 하나의 프레임·오디오 소스
typedef SwingSources = ({
  SwingFrameSource frameSource,
  SwingAudioSource audioSource,
});

/// 자동 감지를 쓸 수 있는 환경인지 (웹은 프레임·오디오 추출 미지원)
final isAutoTrackSupportedProvider = Provider<bool>((Ref ref) => !kIsWeb);

/// 영상 경로 > 소스 (시험에서는 가짜 소스로 교체)
final swingSourcesFactoryProvider =
    Provider<SwingSources Function(String videoPath)>((Ref ref) {
      return (String videoPath) {
        final ProVideoEditorSwingSource source = ProVideoEditorSwingSource(
          videoPath,
        );
        return (frameSource: source, audioSource: source);
      };
    });

final autoTrackServiceProvider = Provider<AutoTrackService>(
  (Ref ref) => const AutoTrackService(),
);

final autoTrackProvider =
    NotifierProvider.autoDispose<AutoTrackNotifier, AutoTrackState>(
      AutoTrackNotifier.new,
    );

/// 자동 감지 진행 관리: 시작·취소·다시 분석, 결과를 판정별 상태로, 후보 적용 표시
class AutoTrackNotifier extends Notifier<AutoTrackState> {
  // 알림 한 줄을 보여 주는 시간
  static const Duration noticeDuration = Duration(milliseconds: 2500);

  String? _videoPath;
  AutoTrackCancellation? _cancellation;
  Timer? _noticeTimer;

  @override
  AutoTrackState build() {
    ref.onDispose(() {
      _cancellation?.cancel();
      _noticeTimer?.cancel();
    });
    return const AutoTrackState();
  }

  /// 분석 시작 (진행 중이던 분석은 취소). 지원하지 않는 환경이면 아무것도 하지 않음
  Future<void> start(String videoPath) async {
    if (!ref.read(isAutoTrackSupportedProvider)) return;
    _videoPath = videoPath;
    _cancellation?.cancel();
    final AutoTrackCancellation cancellation = AutoTrackCancellation();
    _cancellation = cancellation;
    _noticeTimer?.cancel();
    state = const AutoTrackState(
      status: AutoTrackStatus.analyzing,
      canAnalyze: true,
    );
    try {
      final SwingSources sources = ref.read(swingSourcesFactoryProvider)(
        videoPath,
      );
      final AutoTrackResult result = await ref
          .read(autoTrackServiceProvider)
          .analyze(
            frameSource: sources.frameSource,
            audioSource: sources.audioSource,
            cancellation: cancellation,
            onProgress: (double progress) {
              if (!cancellation.isCancelled) {
                state = state.copyWith(progress: progress);
              }
            },
          );
      if (cancellation.isCancelled) return;
      _showResult(result);
    } on AutoTrackCancelledException {
      // 취소는 조용히 끝냄
    } catch (error) {
      if (cancellation.isCancelled) return;
      debugPrint('[auto track] failed : $error');
      _finishWithNotice(AutoTrackNotice.impactNotFound);
    }
  }

  /// 같은 영상 다시 분석
  Future<void> restart() async {
    final String? videoPath = _videoPath;
    if (videoPath != null) await start(videoPath);
  }

  void cancel() {
    _cancellation?.cancel();
    state = state.copyWith(
      status: AutoTrackStatus.idle,
      candidates: const <AutoTrackCandidate>[],
    );
  }

  /// 후보를 편집기에 올린 뒤 호출: 임팩트 시각 기록 + 찾음 알림
  void markApplied(AutoTrackCandidate candidate) {
    state = state.copyWith(impactTime: () => candidate.impactTime);
    _finishWithNotice(AutoTrackNotice.impactFound);
  }

  /// 적용하지 않고 닫음 (직접 찍기, 적용 알약 닫기)
  void dismiss() {
    state = state.copyWith(
      status: AutoTrackStatus.idle,
      candidates: const <AutoTrackCandidate>[],
    );
  }

  /// 판정 > 상태: 자동 채택은 적용 대기, 후보 제시는 최대 3개, 수동은 못 찾음 알림
  void _showResult(AutoTrackResult result) {
    final List<AutoTrackCandidate> candidates = result.candidates;
    switch (result.decision) {
      case ImpactDecision.auto:
        state = state.copyWith(
          status: AutoTrackStatus.awaitingApply,
          candidates: <AutoTrackCandidate>[candidates.first],
        );
      case ImpactDecision.review:
        state = state.copyWith(
          status: AutoTrackStatus.reviewing,
          candidates: candidates
              .take(AutoTrackService.maximumReviewCandidateCount)
              .toList(),
        );
      case ImpactDecision.manual:
        _finishWithNotice(AutoTrackNotice.impactNotFound);
    }
  }

  void _finishWithNotice(AutoTrackNotice notice) {
    _noticeTimer?.cancel();
    state = state.copyWith(
      status: AutoTrackStatus.idle,
      candidates: const <AutoTrackCandidate>[],
      notice: notice,
    );
    _noticeTimer = Timer(noticeDuration, () {
      state = state.copyWith(notice: AutoTrackNotice.none);
    });
  }
}
