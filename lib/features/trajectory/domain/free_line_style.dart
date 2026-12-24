import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 무료로 고를 수 있는 선: 첫 프리셋(투어) 모양 + 고른 색
TrajectoryStyle toFreeLineStyle(TrajectoryStyle style) =>
    trajectoryPresets.first.style.copyWith(color: style.color);

/// 무료에서 잠긴 프리셋인지
bool isLockedPreset(TrajectoryPreset preset) =>
    preset.id != trajectoryPresets.first.id;
