import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/pen_color_palette.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 궤적 프리셋: 고유 id, 표시 이름, 스타일
@immutable
class TrajectoryPreset {
  const TrajectoryPreset({
    required this.id,
    required this.name,
    required this.style,
  });

  final String id;
  final String name;
  final TrajectoryStyle style;
}

/// 프리셋 14종: 투어, 중계 2색, 클린, 볼펜, 형광펜, 네온, 분필, 혜성, 중계, 노을, 얇은 선, 트레이서, 유성, 레이저
/// 첫 프리셋이 새 영상의 기본 스타일, 원근은 모든 프리셋 기본 켬, 펜 질감은 잔상 끔
/// 투어·클린: 불투명 단색 + 강한 원근 + 가장자리 + 지면 페이드 (글로우·잔상·그림자 없음)
const List<TrajectoryPreset> trajectoryPresets = <TrajectoryPreset>[
  TrajectoryPreset(
    id: 'tour',
    name: '투어',
    style: TrajectoryStyle(
      color: PenColorPalette.tourOrangeRed,
      thickness: 9,
      depthLevel: TrajectoryEffectLevel.strong,
      hasEdge: true,
    ),
  ),
  TrajectoryPreset(
    id: 'broadcast_duo',
    name: '중계 2색',
    style: TrajectoryStyle(
      color: PenColorPalette.broadcastDuoBlue,
      peakColor: PenColorPalette.broadcastDuoRed,
      thickness: 6,
    ),
  ),
  TrajectoryPreset(
    id: 'clean',
    name: '클린',
    style: TrajectoryStyle(
      color: PenColorPalette.cleanWhite,
      thickness: 4,
      depthLevel: TrajectoryEffectLevel.strong,
      hasEdge: true,
    ),
  ),
  TrajectoryPreset(
    id: 'ballpen',
    name: '볼펜',
    style: TrajectoryStyle(
      depthLevel: TrajectoryEffectLevel.soft,
      color: PenColorPalette.ballpenBlue,
      thickness: 3,
    ),
  ),
  TrajectoryPreset(
    id: 'highlighter',
    name: '형광펜',
    style: TrajectoryStyle(
      depthLevel: TrajectoryEffectLevel.soft,
      color: PenColorPalette.highlighterYellow,
      thickness: 6,
      texture: TrajectoryTexture.highlighter,
    ),
  ),
  TrajectoryPreset(
    id: 'neon',
    name: '네온',
    style: TrajectoryStyle(
      color: PenColorPalette.neonMint,
      gradientEndColor: PenColorPalette.neonSky,
      thickness: 4,
      glowLevel: TrajectoryEffectLevel.strong,
      depthLevel: TrajectoryEffectLevel.soft,
      streakLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'chalk',
    name: '분필',
    style: TrajectoryStyle(
      depthLevel: TrajectoryEffectLevel.soft,
      color: PenColorPalette.chalkWhite,
      thickness: 6,
      texture: TrajectoryTexture.chalk,
    ),
  ),
  TrajectoryPreset(
    id: 'comet',
    name: '혜성',
    style: TrajectoryStyle(
      color: PenColorPalette.cometYellow,
      thickness: 6,
      tail: TrajectoryTail.long,
      lineEnd: TrajectoryLineEnd.tapered,
      glowLevel: TrajectoryEffectLevel.soft,
      depthLevel: TrajectoryEffectLevel.soft,
      streakLevel: TrajectoryEffectLevel.strong,
      hasBallMarker: true,
    ),
  ),
  TrajectoryPreset(
    id: 'broadcast',
    name: '중계',
    style: TrajectoryStyle(
      color: PenColorPalette.broadcastRed,
      thickness: 8,
      shadowLevel: TrajectoryEffectLevel.soft,
      depthLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'sunset',
    name: '노을',
    style: TrajectoryStyle(
      color: PenColorPalette.sunsetOrange,
      gradientEndColor: PenColorPalette.sunsetPink,
      thickness: 5,
      glowLevel: TrajectoryEffectLevel.soft,
      depthLevel: TrajectoryEffectLevel.soft,
      streakLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'thin_line',
    name: '얇은 선',
    style: TrajectoryStyle(
      depthLevel: TrajectoryEffectLevel.soft,
      color: PenColorPalette.thinLineWhite,
      thickness: 2,
      shadowLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'tracer',
    name: '트레이서',
    style: TrajectoryStyle(
      color: PenColorPalette.tracerRed,
      thickness: 5,
      glowLevel: TrajectoryEffectLevel.soft,
      depthLevel: TrajectoryEffectLevel.strong,
      streakLevel: TrajectoryEffectLevel.soft,
      hasBallMarker: true,
    ),
  ),
  TrajectoryPreset(
    id: 'meteor',
    name: '유성',
    style: TrajectoryStyle(
      color: PenColorPalette.meteorViolet,
      gradientEndColor: PenColorPalette.meteorCyan,
      thickness: 7,
      tail: TrajectoryTail.long,
      lineEnd: TrajectoryLineEnd.tapered,
      glowLevel: TrajectoryEffectLevel.soft,
      depthLevel: TrajectoryEffectLevel.soft,
      streakLevel: TrajectoryEffectLevel.strong,
      isFadeOutEnabled: true,
      hasBallMarker: true,
    ),
  ),
  TrajectoryPreset(
    id: 'laser',
    name: '레이저',
    style: TrajectoryStyle(
      color: PenColorPalette.laserMagenta,
      thickness: 4,
      glowLevel: TrajectoryEffectLevel.strong,
      depthLevel: TrajectoryEffectLevel.strong,
      streakLevel: TrajectoryEffectLevel.soft,
    ),
  ),
];
