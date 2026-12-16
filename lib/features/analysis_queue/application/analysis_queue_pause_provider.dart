import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/analysis_memory_pause_provider.dart';

/// 대기열 분석이 메모리를 기다리며 멈춰 있는지 (대기열 밖 기능의 창구)
final isAnalysisQueuePausedProvider = Provider<bool>(
  (Ref ref) => ref.watch(isAnalysisPausedForMemoryProvider),
);
