import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';

/// 타격 순간 고르기 단계 (#313): idle 없음, picking 필름에서 고르는 중, placingPoints 고른 순간에서도 못 찾아 점을 이어 찍는 중
/// 고른 순간 분석 중은 AutoTrackState.isAnalyzingPickedImpact
enum ImpactPickPhase { idle, picking, placingPoints }

/// 고르기에 들어온 길: manual 버튼(타구 줄·분석 탭), afterAutoNotFound 자동 분석이 타구를 못 찾아 바로 넘어옴, afterAutoFailed 자동 분석 실패(실패 카드와 함께)
enum ImpactPickEntry { manual, afterAutoNotFound, afterAutoFailed }

/// 타격 순간 고르기 상태: 단계, 들어온 길, 마지막으로 고른 시각 (점 찍기는 그 시각에서 시작)
@immutable
class ImpactPickState {
  const ImpactPickState({
    this.phase = ImpactPickPhase.idle,
    this.entry = ImpactPickEntry.manual,
    this.pickedTime,
  });

  final ImpactPickPhase phase;
  final ImpactPickEntry entry;
  final Duration? pickedTime;

  bool get isPicking => phase == ImpactPickPhase.picking;
  bool get isPlacingPoints => phase == ImpactPickPhase.placingPoints;
}

final impactPickProvider =
    NotifierProvider.autoDispose<ImpactPickNotifier, ImpactPickState>(
      ImpactPickNotifier.new,
    );

/// 타격 순간 고르기 흐름: 고르기 시작·취소 > 여기서 분석(고른 시각 기록) > 못 찾으면 점 찍기 이어 가기 > 끝
/// 점 찍기 이어 가기: 점을 찍을 때마다 placingStep 뒤 장면으로 이동
class ImpactPickNotifier extends Notifier<ImpactPickState> {
  // 점 찍기 이어 가기: 점 하나 찍은 뒤 넘어가는 시간 (30fps 3프레임, 날아가는 공이 다음 자리로 옮겨 감)
  static const Duration placingStep = Duration(milliseconds: 100);

  @override
  ImpactPickState build() => const ImpactPickState();

  /// 자동 분석 실패 중 영상을 읽지 못한 사유 3개(파일 접근, 형식, 플랫폼 호출): 고른 순간도 못 읽어 고르기로 넘기지 않음
  static bool isVideoUnreadable(FailureReason? reason) =>
      reason == FailureReason.fileAccess ||
      reason == FailureReason.invalidData ||
      reason == FailureReason.platformCall;

  void startPicking({ImpactPickEntry entry = ImpactPickEntry.manual}) {
    state = ImpactPickState(
      phase: ImpactPickPhase.picking,
      entry: entry,
      pickedTime: state.pickedTime,
    );
  }

  /// 고른 순간 분석을 취소 > 들어온 길 그대로 다시 고르기
  void restartPicking() => startPicking(entry: state.entry);

  /// 고른 시각 기록 > 단계 없음 (분석 진행은 자동 분석 상태가 보여 줌)
  void markPicked(Duration pickedTime) {
    state = ImpactPickState(entry: state.entry, pickedTime: pickedTime);
  }

  /// 고른 순간에서도 못 찾음 > 점 찍기 이어 가기
  void startPlacingPoints() {
    state = ImpactPickState(
      phase: ImpactPickPhase.placingPoints,
      entry: state.entry,
      pickedTime: state.pickedTime,
    );
  }

  /// 고르기·점 찍기 끝 (고른 시각은 다음 고르기를 위해 남김)
  void finish() {
    if (state.phase == ImpactPickPhase.idle) return;
    state = ImpactPickState(entry: state.entry, pickedTime: state.pickedTime);
  }
}
