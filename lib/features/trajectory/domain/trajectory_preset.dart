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

  /// 프리셋 모양 + 지금의 착지 후 페이드 (페이드는 사용자가 따로 고르는 값)
  TrajectoryStyle styleKeepingFadeOut(TrajectoryStyle current) =>
      style.copyWith(isFadeOutEnabled: current.isFadeOutEnabled);

  /// 페이드를 빼고 프리셋 모양 그대로인지
  bool isSameLook(TrajectoryStyle other) => styleKeepingFadeOut(other) == other;
}

/// 프리셋 19종: 투어, 중계 2색, 클린, 볼펜, 형광펜, 네온, 분필, 혜성, 중계, 노을, 얇은 선, 트레이서, 유성, 레이저,
/// 프로 중계, 불꽃, 오로라, 도트, 골드 라인 (머리·착지·정점·흐름 효과 조합)
/// 첫 프리셋이 새 영상의 기본 스타일, 원근은 모든 스타일 상시 (TrajectoryDepth), 펜 질감은 잔상 끔
/// 투어·클린: 불투명 단색 + 지면 페이드 (글로우·잔상·그림자 없음)
const List<TrajectoryPreset> trajectoryPresets = <TrajectoryPreset>[
  TrajectoryPreset(
    id: 'tour',
    name: '투어',
    style: TrajectoryStyle(color: PenColorPalette.tourOrangeRed, thickness: 9),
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
    style: TrajectoryStyle(color: PenColorPalette.cleanWhite, thickness: 4),
  ),
  TrajectoryPreset(
    id: 'ballpen',
    name: '볼펜',
    style: TrajectoryStyle(color: PenColorPalette.ballpenBlue, thickness: 3),
  ),
  TrajectoryPreset(
    id: 'highlighter',
    name: '형광펜',
    style: TrajectoryStyle(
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
      streakLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'chalk',
    name: '분필',
    style: TrajectoryStyle(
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
      streakLevel: TrajectoryEffectLevel.strong,
      headEffect: TrajectoryHeadEffect.ball,
    ),
  ),
  TrajectoryPreset(
    id: 'broadcast',
    name: '중계',
    style: TrajectoryStyle(
      color: PenColorPalette.broadcastRed,
      thickness: 8,
      shadowLevel: TrajectoryEffectLevel.soft,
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
      streakLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'thin_line',
    name: '얇은 선',
    style: TrajectoryStyle(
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
      streakLevel: TrajectoryEffectLevel.soft,
      headEffect: TrajectoryHeadEffect.ball,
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
      streakLevel: TrajectoryEffectLevel.strong,
      isFadeOutEnabled: true,
      headEffect: TrajectoryHeadEffect.ball,
    ),
  ),
  TrajectoryPreset(
    id: 'laser',
    name: '레이저',
    style: TrajectoryStyle(
      color: PenColorPalette.laserMagenta,
      thickness: 4,
      glowLevel: TrajectoryEffectLevel.strong,
      streakLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'pro_broadcast',
    name: '프로 중계',
    style: TrajectoryStyle(
      color: PenColorPalette.proBroadcastRed,
      thickness: 7,
      shadowLevel: TrajectoryEffectLevel.soft,
      headEffect: TrajectoryHeadEffect.flare,
      landingEffect: TrajectoryLandingEffect.ripple,
      hasApexMarker: true,
    ),
  ),
  TrajectoryPreset(
    id: 'spark',
    name: '불꽃',
    style: TrajectoryStyle(
      color: PenColorPalette.sparkOrange,
      gradientEndColor: PenColorPalette.sparkGold,
      thickness: 6,
      lineEnd: TrajectoryLineEnd.tapered,
      glowLevel: TrajectoryEffectLevel.soft,
      headEffect: TrajectoryHeadEffect.sparks,
      landingEffect: TrajectoryLandingEffect.burst,
    ),
  ),
  TrajectoryPreset(
    id: 'aurora',
    name: '오로라',
    style: TrajectoryStyle(
      color: PenColorPalette.auroraMint,
      gradientEndColor: PenColorPalette.auroraViolet,
      thickness: 5,
      glowLevel: TrajectoryEffectLevel.strong,
      headEffect: TrajectoryHeadEffect.flare,
      landingEffect: TrajectoryLandingEffect.ripple,
      isFlowEnabled: true,
    ),
  ),
  TrajectoryPreset(
    id: 'dot',
    name: '도트',
    style: TrajectoryStyle(
      color: PenColorPalette.dotWhite,
      thickness: 6,
      shadowLevel: TrajectoryEffectLevel.soft,
      headEffect: TrajectoryHeadEffect.ball,
      landingEffect: TrajectoryLandingEffect.ripple,
      hasApexMarker: true,
      linePattern: TrajectoryLinePattern.dotted,
    ),
  ),
  TrajectoryPreset(
    id: 'gold_line',
    name: '골드 라인',
    style: TrajectoryStyle(
      color: PenColorPalette.goldLine,
      thickness: 5,
      glowLevel: TrajectoryEffectLevel.soft,
      headEffect: TrajectoryHeadEffect.flare,
      landingEffect: TrajectoryLandingEffect.burst,
      hasApexMarker: true,
      isFlowEnabled: true,
    ),
  ),
];
