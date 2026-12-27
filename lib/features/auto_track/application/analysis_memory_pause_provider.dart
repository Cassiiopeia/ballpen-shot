import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';

/// 메모리 바닥에서 분석이 멈춰 있는지 (#471): 이어 갈 수 있으면 스스로 false 로 돌아옴, 화면이 읽기만 함
final isAnalysisPausedForMemoryProvider = Provider<bool>((Ref ref) {
  final ValueNotifier<bool> source =
      MemoryBudgetController.shared.isPausedForMemory;
  void onChanged() => ref.invalidateSelf();
  source.addListener(onChanged);
  ref.onDispose(() => source.removeListener(onChanged));
  return source.value;
});

/// 분석 중 휴대폰이 뜨거운지: 화면 안내 문구용
final isAnalysisDeviceHotProvider = Provider<bool>((Ref ref) {
  final ValueNotifier<bool> source = MemoryBudgetController.shared.isDeviceHot;
  void onChanged() => ref.invalidateSelf();
  source.addListener(onChanged);
  ref.onDispose(() => source.removeListener(onChanged));
  return source.value;
});
