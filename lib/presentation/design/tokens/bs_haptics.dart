import 'package:flutter/services.dart';

/// 햅틱 단계 3개: selection 고르기·칸 넘어감, light 버튼 동작, medium 모드 진입·되돌릴 수 있는 삭제
abstract final class BsHaptics {
  static void selection() => HapticFeedback.selectionClick();

  static void light() => HapticFeedback.lightImpact();

  static void medium() => HapticFeedback.mediumImpact();
}
