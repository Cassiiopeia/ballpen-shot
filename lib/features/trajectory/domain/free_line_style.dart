import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/pen_color_palette.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 저장한 기본 선이 없을 때의 새 영상 선: 투어 + 자동 페이드 켬 (#1009)
final TrajectoryStyle unsavedDefaultLineStyle = trajectoryPresets.first.style
    .copyWith(isFadeOutEnabled: true);

/// 무료로 고를 수 있는 선: 투어 모양 + 직접 고른 색 (PRO 선에서 따라온 색은 투어 색) + 자동 페이드
TrajectoryStyle toFreeLineStyle(TrajectoryStyle style) {
  final TrajectoryStyle tourStyle = trajectoryPresets.first.style;
  return tourStyle.copyWith(
    color: _isColorFromLockedPreset(style) ? tourStyle.color : style.color,
    isFadeOutEnabled: style.isFadeOutEnabled,
  );
}

// 색 고르기에도 있는 프리셋 색 (흰, 노랑, 파랑): 프리셋 모양 그대로일 때만 따라온 색
const List<Color> _pickerSharedColors = <Color>[
  PenColorPalette.thinLineWhite,
  PenColorPalette.highlighterYellow,
  PenColorPalette.ballpenBlue,
];

bool _isColorFromLockedPreset(TrajectoryStyle style) => trajectoryPresets.any(
  (TrajectoryPreset preset) =>
      isLockedPreset(preset) &&
      preset.style.color == style.color &&
      (!_pickerSharedColors.contains(style.color) || preset.isSameLook(style)),
);

/// 무료에서 잠긴 프리셋인지
bool isLockedPreset(TrajectoryPreset preset) =>
    preset.id != trajectoryPresets.first.id;
