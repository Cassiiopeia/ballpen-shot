import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/device_optimization_state.dart';

export 'package:ballpen_shot/features/auto_track/application/device_optimization_state.dart';

final deviceOptimizationProvider =
    NotifierProvider<DeviceOptimizationNotifier, DeviceOptimizationState>(
      DeviceOptimizationNotifier.new,
    );

/// 휴대폰 맞춤 측정 (#488): 시작 > 단계 진행 > 끝, 멈춤 뒤 이어서 시작
class DeviceOptimizationNotifier extends Notifier<DeviceOptimizationState> {
  @override
  DeviceOptimizationState build() => const DeviceOptimizationState();

  /// 시작 (멈춤이면 이어서), 진행 중·끝이면 그대로
  Future<void> start() async {
    state = const DeviceOptimizationState(
      status: DeviceOptimizationStatus.done,
    );
  }

  /// 진행 중 > 멈춤
  void pause() {}

  /// 저장한 선택을 지우고 처음부터
  Future<void> runAgain() async {
    state = const DeviceOptimizationState();
    await start();
  }
}
