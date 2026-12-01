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

/// 프리셋 8종: 볼펜, 형광펜, 네온, 분필, 혜성, 중계, 노을, 얇은 선
const List<TrajectoryPreset> trajectoryPresets = <TrajectoryPreset>[
  TrajectoryPreset(
    id: 'ballpen',
    name: '볼펜',
    style: TrajectoryStyle(color: _ballpenBlue, thickness: 3),
  ),
  TrajectoryPreset(
    id: 'highlighter',
    name: '형광펜',
    style: TrajectoryStyle(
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
    ),
  ),
  TrajectoryPreset(
    id: 'chalk',
    name: '분필',
    style: TrajectoryStyle(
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
    ),
  ),
  TrajectoryPreset(
    id: 'thin_line',
    name: '얇은 선',
    style: TrajectoryStyle(
      color: _thinLineWhite,
      thickness: 2,
      shadowLevel: TrajectoryEffectLevel.soft,
    ),
  ),
];
