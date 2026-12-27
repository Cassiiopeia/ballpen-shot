import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 저장한 기본 선이 없을 때의 새 영상 선: 투어 + 자동 페이드 켬 (#1009)
final TrajectoryStyle unsavedDefaultLineStyle = trajectoryPresets.first.style
    .copyWith(isFadeOutEnabled: true);

/// 무료로 고를 수 있는 선: 첫 프리셋(투어) 모양 + 고른 색 + 자동 페이드
TrajectoryStyle toFreeLineStyle(TrajectoryStyle style) => trajectoryPresets
    .first
    .style
    .copyWith(color: style.color, isFadeOutEnabled: style.isFadeOutEnabled);

/// 무료에서 잠긴 프리셋인지
bool isLockedPreset(TrajectoryPreset preset) =>
    preset.id != trajectoryPresets.first.id;
