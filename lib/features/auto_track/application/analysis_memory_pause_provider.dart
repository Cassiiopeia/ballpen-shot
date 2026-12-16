import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 분석이 메모리를 기다리며 잠시 멈춰 있는지 (스스로 false로 돌아옴)
/// 임시 자리표시 (#482): 실제 멈춤 판정은 #471이 이 제공자를 덮어 채움
final isAnalysisPausedForMemoryProvider = Provider<bool>((Ref ref) => false);
