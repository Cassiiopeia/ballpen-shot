import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';

/// 자동 감지 진행 단계: idle 없음, analyzing 분석 중, awaitingApply 자동 채택 결과 적용 대기, reviewing 후보 고르는 중
enum AutoTrackStatus { idle, analyzing, awaitingApply, reviewing }

/// 잠깐 보여 주는 알림: none 없음, impactFound 찾음, impactNotFound 못 찾음
enum AutoTrackNotice { none, impactFound, impactNotFound }

/// 자동 감지 화면 상태: 단계, 진행률, 후보, 적용된 임팩트 시각, 알림
@immutable
class AutoTrackState {
  const AutoTrackState({
    this.status = AutoTrackStatus.idle,
    this.progress = 0,
    this.candidates = const <AutoTrackCandidate>[],
    this.impactTime,
    this.notice = AutoTrackNotice.none,
    this.canAnalyze = false,
  });

  final AutoTrackStatus status;
  // 0..1
  final double progress;
  // awaitingApply: 적용할 후보 1개, reviewing: 고를 후보 최대 3개
  final List<AutoTrackCandidate> candidates;
  // 적용된 임팩트 시각 (스크러버 표시용)
  final Duration? impactTime;
  final AutoTrackNotice notice;
  // 분석할 영상이 지정돼 다시 분석할 수 있는지
  final bool canAnalyze;

  AutoTrackState copyWith({
    AutoTrackStatus? status,
    double? progress,
    List<AutoTrackCandidate>? candidates,
    Duration? Function()? impactTime,
    AutoTrackNotice? notice,
    bool? canAnalyze,
  }) {
    return AutoTrackState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      candidates: candidates ?? this.candidates,
      impactTime: impactTime != null ? impactTime() : this.impactTime,
      notice: notice ?? this.notice,
      canAnalyze: canAnalyze ?? this.canAnalyze,
    );
  }
}
