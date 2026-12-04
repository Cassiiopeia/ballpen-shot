import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';

/// 앱 수준 지연 삭제 (보관함 화면이 바뀌어도 되돌리기 유지)
final shotDeletionProvider =
    NotifierProvider<ShotDeletionNotifier, ShotDeletionState>(
      ShotDeletionNotifier.new,
    );

/// 되돌릴 수 있는 삭제 1건: 알림 구분 번호 + 삭제할 샷
@immutable
class UndoableShotDeletion {
  const UndoableShotDeletion({required this.id, required this.shotIds});

  final int id;
  final Set<String> shotIds;
}

/// 지연 삭제 상태: 되돌릴 수 있는 삭제(없으면 null) + 격자에서 숨길 샷 (실제 삭제가 끝날 때까지 숨김)
@immutable
class ShotDeletionState {
  const ShotDeletionState({
    this.undoableDeletion,
    this.hiddenShotIds = const <String>{},
  });

  final UndoableShotDeletion? undoableDeletion;
  final Set<String> hiddenShotIds;
}

/// 샷 지연 삭제: 바로 숨김 > 되돌리기 기간(5초) > 실제 삭제
/// 기간 전 실제 삭제 3곳: 다음 삭제 시작, 다른 화면 이동·앱 백그라운드(홈 화면이 호출)
/// 앱이 그 전에 강제 종료되면 삭제하지 않은 채 남음 (데이터 유실·고아 파일 없음)
class ShotDeletionNotifier extends Notifier<ShotDeletionState> {
  // 되돌리기 알림을 띄워 두는 시간
  static const Duration undoWindowDuration = Duration(seconds: 5);

  Timer? _commitTimer;
  int _nextDeletionId = 0;

  @override
  ShotDeletionState build() {
    ref.onDispose(() => _commitTimer?.cancel());
    return const ShotDeletionState();
  }

  /// 삭제 예약: 이전 예약은 바로 실제 삭제 > 새 샷 숨김 > 기간 뒤 실제 삭제
  void scheduleDeletion(Set<String> shotIds) {
    if (shotIds.isEmpty) return;
    unawaited(commitPendingDeletion());
    final UndoableShotDeletion deletion = UndoableShotDeletion(
      id: _nextDeletionId++,
      shotIds: Set<String>.unmodifiable(shotIds),
    );
    state = ShotDeletionState(
      undoableDeletion: deletion,
      hiddenShotIds: <String>{...state.hiddenShotIds, ...shotIds},
    );
    _commitTimer = Timer(undoWindowDuration, commitPendingDeletion);
  }

  /// 되돌리기: 예약 취소 > 숨긴 샷 다시 보임 (원래 자리 = 보관함 정렬 그대로)
  void undoDeletion() {
    final UndoableShotDeletion? deletion = state.undoableDeletion;
    if (deletion == null) return;
    _commitTimer?.cancel();
    state = ShotDeletionState(
      hiddenShotIds: state.hiddenShotIds.difference(deletion.shotIds),
    );
  }

  /// 예약된 삭제를 지금 실행 (예약이 없으면 아무것도 안 함, 삭제가 끝날 때까지 숨김 유지)
  Future<void> commitPendingDeletion() async {
    final UndoableShotDeletion? deletion = state.undoableDeletion;
    if (deletion == null) return;
    _commitTimer?.cancel();
    state = ShotDeletionState(hiddenShotIds: state.hiddenShotIds);
    await ref.read(shotLibraryProvider.notifier).deleteShots(deletion.shotIds);
    if (!ref.mounted) return;
    state = ShotDeletionState(
      undoableDeletion: state.undoableDeletion,
      hiddenShotIds: state.hiddenShotIds.difference(deletion.shotIds),
    );
  }
}
