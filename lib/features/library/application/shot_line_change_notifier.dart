import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_line_change.dart';

final shotLineChangeProvider =
    NotifierProvider<ShotLineChangeNotifier, ShotLineChangeResult?>(
      ShotLineChangeNotifier.new,
    );

/// 한 번의 선 바꾸기 결과: 바꾼 수, 실패한 수, 되돌릴 때 쓰는 샷별 원래 내용
@immutable
class ShotLineChangeResult {
  const ShotLineChangeResult({
    required this.id,
    required this.failedCount,
    this.previousContentByShotId = const <String, ShotContent>{},
    this.isUndone = false,
  });

  final int id;
  final int failedCount;

  /// 바꾼 샷의 원래 편집 내용 (되돌리기 결과에서는 비어 있음)
  final Map<String, ShotContent> previousContentByShotId;

  /// 되돌리기를 한 결과인지
  final bool isUndone;

  int get changedCount => previousContentByShotId.length;

  bool get canUndo => previousContentByShotId.isNotEmpty;
}

/// 여러 샷의 선 바꾸기: 묶음 저장 > 결과 알림(되돌리기), 일부 묶음이 실패해도 나머지는 유지
class ShotLineChangeNotifier extends Notifier<ShotLineChangeResult?> {
  // 색인 쓰기 1번에 담는 샷 수 (실패 단위, 묶음 사이에 화면이 그려짐)
  static const int batchShotCount = 25;

  // 되돌리기 알림을 띄워 두는 시간
  static const Duration noticeDuration = Duration(seconds: 8);

  Timer? _hideTimer;
  int _lastResultId = 0;
  bool _isRunning = false;

  @override
  ShotLineChangeResult? build() {
    ref.onDispose(() => _hideTimer?.cancel());
    return null;
  }

  /// 알림 닫기 (알림에서 다른 동작을 골랐을 때)
  void dismiss() {
    _hideTimer?.cancel();
    state = null;
  }

  /// 고른 샷에 change 적용 (palette: 색을 바꿀 때 그라데이션 끝 색을 고르는 견본)
  Future<void> apply(
    Set<String> shotIds,
    ShotLineChange change,
    List<Color> palette,
  ) async {
    final ShotLibraryState? library = ref.read(shotLibraryProvider).value;
    if (_isRunning || library == null || change.isEmpty) return;
    final Map<String, ShotContent> previous = <String, ShotContent>{
      for (final Shot shot in library.shots)
        if (shotIds.contains(shot.id)) shot.id: shot.content,
    };
    final Set<String> changedIds = await _save(
      shotIds,
      (Shot latestShot, DateTime now) => latestShot.copyWith(
        content: change.applyTo(latestShot.content, palette),
        updatedAt: now,
      ),
    );
    _show(
      ShotLineChangeResult(
        id: ++_lastResultId,
        failedCount: shotIds.length - changedIds.length,
        previousContentByShotId: <String, ShotContent>{
          for (final String shotId in changedIds)
            if (previous[shotId] case final ShotContent content)
              shotId: content,
        },
      ),
    );
  }

  /// 샷마다 원래 선으로 되돌림 (선과 프리셋 선택만, 그 뒤 고친 점·글자는 유지)
  Future<void> undo() async {
    final ShotLineChangeResult? lastChange = state;
    if (_isRunning || lastChange == null || !lastChange.canUndo) return;
    final Map<String, ShotContent> previous =
        lastChange.previousContentByShotId;
    state = null;
    final Set<String> restoredIds = await _save(
      previous.keys.toSet(),
      (Shot latestShot, DateTime now) => latestShot.copyWith(
        content: latestShot.content.withStyle(
          previous[latestShot.id]!.style,
          previous[latestShot.id]!.selectedPresetId,
        ),
        updatedAt: now,
      ),
    );
    _show(
      ShotLineChangeResult(
        id: ++_lastResultId,
        failedCount: previous.length - restoredIds.length,
        isUndone: true,
      ),
    );
  }

  /// 묶음마다 저장 > 저장된 샷 id, 걸린 시간 기록
  Future<Set<String>> _save(
    Set<String> shotIds,
    Shot Function(Shot latestShot, DateTime now) change,
  ) async {
    _isRunning = true;
    final Stopwatch stopwatch = Stopwatch()..start();
    final List<String> orderedIds = shotIds.toList();
    final Set<String> savedIds = <String>{};
    try {
      for (int start = 0; start < orderedIds.length; start += batchShotCount) {
        savedIds.addAll(
          await ref
              .read(shotLibraryProvider.notifier)
              .updateShots(
                'line change',
                orderedIds.skip(start).take(batchShotCount).toSet(),
                change,
              ),
        );
      }
    } finally {
      _isRunning = false;
    }
    AppLogger.info(
      'shot line change',
      'saved ${savedIds.length}/${shotIds.length} in ${stopwatch.elapsedMilliseconds}ms',
    );
    return savedIds;
  }

  void _show(ShotLineChangeResult result) {
    if (!ref.mounted) return;
    _hideTimer?.cancel();
    state = result;
    _hideTimer = Timer(noticeDuration, () {
      if (ref.mounted) state = null;
    });
  }
}
