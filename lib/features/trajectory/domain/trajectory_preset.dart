import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

// 프리셋 색 (ARGB)
const Color _ballpenBlue = Color(0xFF2F6BFF);
const Color _highlighterYellow = Color(0xFFFFE600);
const Color _neonMint = Color(0xFF3DFFB4);
const Color _neonSky = Color(0xFF38C6FF);
const Color _chalkWhite = Color(0xFFF7F5EE);
const Color _cometYellow = Color(0xFFFFD84A);
const Color _broadcastRed = Color(0xFFFF2D2D);
const Color _sunsetOrange = Color(0xFFFF8A1F);
const Color _sunsetPink = Color(0xFFFF4F9A);
const Color _thinLineWhite = Color(0xFFFFFFFF);
const Color _tracerRed = Color(0xFFFF3B4E);
const Color _meteorViolet = Color(0xFF7B5CFF);
const Color _meteorCyan = Color(0xFF3FD0FF);
const Color _laserMagenta = Color(0xFFFF2BD6);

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

/// 프리셋 11종: 볼펜, 형광펜, 네온, 분필, 혜성, 중계, 노을, 얇은 선, 트레이서, 유성, 레이저
/// 원근은 모든 프리셋 기본 켬 (가까우면 굵고 멀어지면 가늘게), 펜 질감은 잔상 끔
const List<TrajectoryPreset> trajectoryPresets = <TrajectoryPreset>[
  TrajectoryPreset(
    id: 'ballpen',
    name: '볼펜',
    style: TrajectoryStyle(
      depthLevel: TrajectoryEffectLevel.soft,
      color: _ballpenBlue,
      thickness: 3,
    ),
  ),
  TrajectoryPreset(
    id: 'highlighter',
    name: '형광펜',
    style: TrajectoryStyle(
      depthLevel: TrajectoryEffectLevel.soft,
      color: _highlighterYellow,
      thickness: 6,
      texture: TrajectoryTexture.highlighter,
    ),
  ),
  TrajectoryPreset(
    id: 'neon',
    name: '네온',
    style: TrajectoryStyle(
      color: _neonMint,
      gradientEndColor: _neonSky,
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
      color: _chalkWhite,
      thickness: 6,
      texture: TrajectoryTexture.chalk,
    ),
  ),
  TrajectoryPreset(
    id: 'comet',
    name: '혜성',
    style: TrajectoryStyle(
      color: _cometYellow,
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
      color: _broadcastRed,
      thickness: 8,
      shadowLevel: TrajectoryEffectLevel.soft,
      depthLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'sunset',
    name: '노을',
    style: TrajectoryStyle(
      color: _sunsetOrange,
      gradientEndColor: _sunsetPink,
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
      color: _thinLineWhite,
      thickness: 2,
      shadowLevel: TrajectoryEffectLevel.soft,
    ),
  ),
  TrajectoryPreset(
    id: 'tracer',
    name: '트레이서',
    style: TrajectoryStyle(
      color: _tracerRed,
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
      color: _meteorViolet,
      gradientEndColor: _meteorCyan,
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
      color: _laserMagenta,
      thickness: 4,
      glowLevel: TrajectoryEffectLevel.strong,
      depthLevel: TrajectoryEffectLevel.strong,
      streakLevel: TrajectoryEffectLevel.soft,
    ),
  ),
];
