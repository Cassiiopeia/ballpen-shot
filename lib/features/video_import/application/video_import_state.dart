import 'package:flutter/foundation.dart';

/// 가져오기 단계: idle 없음, preparing 고른 영상을 기기로 가져오는 중(개수 모름), importing 하나씩 보관함에 넣는 중,
/// completed 끝까지 넣음(잠깐 12/12를 가득 보이고 사라짐), cancelled 취소로 멈춤(잠깐 안내), stoppedForLowSpace 복사 전 저장 공간 부족으로 멈춤, stoppedForSaveFailure 복사·저장이 실패해 멈춤,
/// interrupted 지난 실행이 중간에 끊김
enum VideoImportPhase {
  idle,
  preparing,
  importing,
  completed,
  cancelled,
  stoppedForLowSpace,
  stoppedForSaveFailure,
  interrupted,
}

/// 가져오기 한 번의 상태: 단계, 전체 수(importing부터), 끝낸 수, 못 가져온 수(멈춘 단계에서만)
@immutable
class VideoImportState {
  const VideoImportState({
    this.phase = VideoImportPhase.idle,
    this.totalCount = 0,
    this.importedCount = 0,
    this.notImportedCount = 0,
  });

  final VideoImportPhase phase;
  final int totalCount;
  final int importedCount;
  // 멈춘 뒤 보관함에 들어오지 못한 영상 수
  final int notImportedCount;

  /// 분석 카드 자리를 쓰는 단계 (끝낸 수·취소 안내 포함)
  bool get isShownInBar =>
      phase == VideoImportPhase.preparing ||
      phase == VideoImportPhase.importing ||
      phase == VideoImportPhase.completed ||
      phase == VideoImportPhase.cancelled;

  /// 실행 중 (새로 고르기·두 번 시작 막음)
  bool get isRunning =>
      phase == VideoImportPhase.preparing ||
      phase == VideoImportPhase.importing;

  /// 개수를 아직 모름 (진행 막대는 잔잔한 대기 표시)
  bool get isCountUnknown => phase == VideoImportPhase.preparing;

  /// 진행 막대 값 0..1 (개수를 모르면 null)
  double? get progressFraction => switch (phase) {
    VideoImportPhase.importing =>
      totalCount == 0 ? null : importedCount / totalCount,
    VideoImportPhase.completed => 1,
    _ => null,
  };

  /// 진행 고리를 그릴지: 취소 안내는 그림과 글자만 (끝나지 않은 일을 진행 중·완료로 보이지 않음)
  bool get hasProgressBar => phase != VideoImportPhase.cancelled;

  VideoImportState copyWith({
    VideoImportPhase? phase,
    int? totalCount,
    int? importedCount,
    int? notImportedCount,
  }) => VideoImportState(
    phase: phase ?? this.phase,
    totalCount: totalCount ?? this.totalCount,
    importedCount: importedCount ?? this.importedCount,
    notImportedCount: notImportedCount ?? this.notImportedCount,
  );
}
