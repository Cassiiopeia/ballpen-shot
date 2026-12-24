import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 받아들였지만 아직 샷이 없는 새 영상 수: 복사 중인 영상도 남은 분석 수에서 뺌
final reservedNewVideoCountProvider =
    NotifierProvider<ReservedNewVideoCountNotifier, int>(
      ReservedNewVideoCountNotifier.new,
    );

class ReservedNewVideoCountNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void reserve(int videoCount) => state += videoCount;

  void release(int videoCount) => state = math.max(state - videoCount, 0);
}
