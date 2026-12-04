import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// 오래 눌러 끌기 선택 한 번: 시작 칸 <-> 지금 칸 사이(화면 순서)를 모두 고르거나 모두 풂
/// 시작 칸이 골라져 있었으면 푸는 끌기, 아니면 고르는 끌기 (범위 밖은 끌기 전 선택 그대로)
@immutable
class ShotDragSelection {
  ShotDragSelection.start({
    required this.anchorShotId,
    required Set<String> selectedShotIdsBeforeDrag,
  }) : selectedShotIdsBeforeDrag = Set<String>.unmodifiable(
         selectedShotIdsBeforeDrag,
       ),
       isSelectingRange = !selectedShotIdsBeforeDrag.contains(anchorShotId);

  final String anchorShotId;
  final Set<String> selectedShotIdsBeforeDrag;
  final bool isSelectingRange;

  /// 지금 칸까지 끌었을 때의 선택 (화면에 없는 칸이면 시작 칸만 반영)
  Set<String> selectThrough(String currentShotId, List<String> orderedShotIds) {
    final int anchorPosition = orderedShotIds.indexOf(anchorShotId);
    final int currentPosition = orderedShotIds.indexOf(currentShotId);
    final List<String> rangeShotIds = anchorPosition < 0
        ? const <String>[]
        : currentPosition < 0
        ? <String>[anchorShotId]
        : orderedShotIds.sublist(
            math.min(anchorPosition, currentPosition),
            math.max(anchorPosition, currentPosition) + 1,
          );
    return isSelectingRange
        ? <String>{...selectedShotIdsBeforeDrag, ...rangeShotIds}
        : selectedShotIdsBeforeDrag.difference(rangeShotIds.toSet());
  }
}
