import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final libraryNoticeProvider =
    NotifierProvider<LibraryNoticeNotifier, LibraryNotice?>(
      LibraryNoticeNotifier.new,
    );

/// 보관함 한 줄 알림: 문구, 강조할 샷 칸 (새 알림마다 id 증가)
@immutable
class LibraryNotice {
  const LibraryNotice({
    required this.id,
    required this.message,
    required this.highlightedShotId,
  });

  final int id;
  final String message;
  final String highlightedShotId;
}

/// 보관함 알림 4개: 분석 중 편집 저장, 저장한 선이 있는 샷의 분석 끝, 꺼졌던 분석 이어 하기, 거듭 꺼져 멈춤 (잠시 보인 뒤 사라짐)
class LibraryNoticeNotifier extends Notifier<LibraryNotice?> {
  static const String editSavedWhileAnalyzingMessage = '저장했어요';
  static const String analysisFinishedWithPendingMessage = '분석이 끝났어요';

  static const String analysisResumedAfterExitMessage = '앱이 꺼졌던 영상을 이어서 분석해요';

  static const String analysisPausedMessage = '앱이 두 번 꺼져 멈췄어요. 눌러서 이어 하세요';

  // 알림·칸 강조가 보이는 시간
  static const Duration noticeDuration = Duration(seconds: 4);

  Timer? _hideTimer;
  int _lastNoticeId = 0;

  @override
  LibraryNotice? build() {
    ref.onDispose(() => _hideTimer?.cancel());
    return null;
  }

  /// 편집 화면 완료 시 분석이 아직 도는 샷
  void showEditSavedWhileAnalyzing(String shotId) =>
      _show(editSavedWhileAnalyzingMessage, shotId);

  /// 저장한 선이 있어 결과가 적용 대기로 남은 샷
  void showAnalysisFinishedWithPending(String shotId) =>
      _show(analysisFinishedWithPendingMessage, shotId);

  /// 직전 실행이 분석 중 꺼져 다시 대기하는 샷
  void showAnalysisResumedAfterExit(String shotId) =>
      _show(analysisResumedAfterExitMessage, shotId);

  /// 거듭 꺼져 자동 시작을 멈춘 샷
  void showAnalysisPaused(String shotId) =>
      _show(analysisPausedMessage, shotId);

  void _show(String message, String shotId) {
    _hideTimer?.cancel();
    _lastNoticeId++;
    state = LibraryNotice(
      id: _lastNoticeId,
      message: message,
      highlightedShotId: shotId,
    );
    _hideTimer = Timer(noticeDuration, () {
      if (ref.mounted) state = null;
    });
  }
}
