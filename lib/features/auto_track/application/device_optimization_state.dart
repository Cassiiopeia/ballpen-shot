import 'package:flutter/foundation.dart';

/// 휴대폰 맞춤 측정 상태 4개: 시작 전, 진행 중, 끝(CPU 로 남아도 끝), 멈춤(이어서 시작 가능)
enum DeviceOptimizationStatus { notStarted, running, done, stopped }

/// 휴대폰 맞춤 측정: 상태 + 실제로 끝낸 단계 수
@immutable
class DeviceOptimizationState {
  const DeviceOptimizationState({
    this.status = DeviceOptimizationStatus.notStarted,
    this.completedStepCount = 0,
    this.totalStepCount = 0,
  });

  final DeviceOptimizationStatus status;
  final int completedStepCount;
  final int totalStepCount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeviceOptimizationState &&
          other.status == status &&
          other.completedStepCount == completedStepCount &&
          other.totalStepCount == totalStepCount;

  @override
  int get hashCode =>
      Object.hash(status, completedStepCount, totalStepCount);
}
