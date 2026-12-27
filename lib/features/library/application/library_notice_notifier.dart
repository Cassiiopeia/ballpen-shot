import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final libraryNoticeProvider =
    NotifierProvider<LibraryNoticeNotifier, LibraryNotice?>(
      LibraryNoticeNotifier.new,
    );

/// 보관함 알림 종류 9개: 목록 복구, 분석 중 편집 저장, 저장 완료, 적용 대기 남은 분석 끝, 꺼졌던 분석 이어 하기, 삭제 실패, 저장 실패, 거듭 꺼져 멈춤, 이어 저장에 샷 모자람
enum LibraryNoticeKind {
  editSavedWhileAnalyzing,
  shotSaved,
  analysisFinishedWithPending,
  analysisResumedAfterExit,
  deleteFailed,
  changeFailed,
  analysisPaused,
  indexRecovered,
  joinNeedsMoreShots,
}

/// 보관함 한 줄 알림: 종류, 강조할 샷 칸 (새 알림마다 id 증가)
@immutable
class LibraryNotice {
  const LibraryNotice({
    required this.id,
    required this.kind,
    required this.highlightedShotId,
    this.hasSaveVideoAction = false,
  });

  final int id;
  final LibraryNoticeKind kind;
  final String highlightedShotId;
  // 알림 옆 "영상 저장" 동작 버튼을 보일지
  final bool hasSaveVideoAction;
}

/// 보관함 알림 9개: 목록 복구, 저장 완료(영상 저장 동작), 분석 중 편집 저장, 저장한 선이 있는 샷의 분석 끝, 꺼졌던 분석 이어 하기, 거듭 꺼져 멈춤, 삭제 실패, 저장 실패, 이어 저장에 샷이 모자람 (잠시 보인 뒤 사라짐)
class LibraryNoticeNotifier extends Notifier<LibraryNotice?> {
  // 알림·칸 강조가 보이는 시간 (동작 버튼이 있으면 누를 시간까지)
  static const Duration noticeDuration = Duration(seconds: 4);
  static const Duration actionNoticeDuration = Duration(seconds: 7);

  Timer? _hideTimer;
  int _lastNoticeId = 0;

  @override
  LibraryNotice? build() {
    ref.onDispose(() => _hideTimer?.cancel());
    return null;
  }

  /// 깨진 색인에서 목록을 다시 만듦 (강조할 칸 없음)
  void showIndexRecovered() => _show(LibraryNoticeKind.indexRecovered, '');

  /// 1개 이하로 고른 채 이어 저장을 누름 (강조할 칸 없음)
  void showJoinNeedsMoreShots() =>
      _show(LibraryNoticeKind.joinNeedsMoreShots, '');

  /// 편집 화면 완료 시 분석이 아직 도는 샷
  void showEditSavedWhileAnalyzing(String shotId) =>
      _show(LibraryNoticeKind.editSavedWhileAnalyzing, shotId);

  /// 편집 화면 완료로 보관함에 저장한 샷: 영상으로도 저장할 수 있으면 "영상 저장" 동작을 붙임
  void showShotSaved(String shotId, {required bool canSaveVideo}) => _show(
    LibraryNoticeKind.shotSaved,
    shotId,
    hasSaveVideoAction: canSaveVideo,
  );

  /// 알림의 동작 버튼을 눌렀거나 더 보일 필요가 없을 때 바로 내림
  void dismiss() {
    _hideTimer?.cancel();
    state = null;
  }

  /// 저장한 선이 있어 결과가 적용 대기로 남은 샷
  void showAnalysisFinishedWithPending(String shotId) =>
      _show(LibraryNoticeKind.analysisFinishedWithPending, shotId);

  /// 직전 실행이 분석 중 꺼져 다시 대기하는 샷
  void showAnalysisResumedAfterExit(String shotId) =>
      _show(LibraryNoticeKind.analysisResumedAfterExit, shotId);

  /// 거듭 꺼져 자동 시작을 멈춘 샷
  void showAnalysisPaused(String shotId) =>
      _show(LibraryNoticeKind.analysisPaused, shotId);

  /// 삭제 실패: 다시 나타난 샷을 강조
  void showDeleteFailed(String shotId) =>
      _show(LibraryNoticeKind.deleteFailed, shotId);

  /// 즐겨찾기·기본 스타일 저장 실패
  void showChangeFailed(String shotId) =>
      _show(LibraryNoticeKind.changeFailed, shotId);

  void _show(
    LibraryNoticeKind kind,
    String shotId, {
    bool hasSaveVideoAction = false,
  }) {
    _hideTimer?.cancel();
    _lastNoticeId++;
    state = LibraryNotice(
      id: _lastNoticeId,
      kind: kind,
      highlightedShotId: shotId,
      hasSaveVideoAction: hasSaveVideoAction,
    );
    _hideTimer = Timer(
      hasSaveVideoAction ? actionNoticeDuration : noticeDuration,
      () {
        if (ref.mounted) state = null;
      },
    );
  }
}
