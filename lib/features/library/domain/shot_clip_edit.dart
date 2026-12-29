import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot_frame.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 치는 순간 느리게: 배속 값
enum ShotSlowMotion {
  off(1),
  half(0.5),
  quarter(0.25);

  const ShotSlowMotion(this.factor);

  final double factor;
}

/// 영상 자체에 거는 간단한 편집 (선·표식과 별개): 원본 소리 끄기, 화면 비율, 치는 순간 느리게
/// 기본값(none)이면 저장 키를 남기지 않아 저장 결과와 파일 내용이 편집 전과 같음
@immutable
class ShotClipEdit {
  const ShotClipEdit({
    this.isSoundMuted = false,
    this.aspectRatio = ShotAspectRatio.original,
    this.frameCenter,
    this.slowMotion = ShotSlowMotion.off,
  });

  static const ShotClipEdit none = ShotClipEdit();

  // JSON 키
  static const String _isSoundMutedKey = 'isSoundMuted';
  static const String _aspectRatioKey = 'aspectRatio';
  static const String _frameCenterKey = 'frameCenter';
  static const String _slowMotionKey = 'slowMotion';

  // true: 저장 영상에 소리 트랙 없음
  final bool isSoundMuted;
  final ShotAspectRatio aspectRatio;
  // 손으로 옮긴 영역 중심 (저장 좌표, null: 자동 자리)
  final Offset? frameCenter;
  final ShotSlowMotion slowMotion;

  bool get isNone => this == none;

  ShotClipEdit copyWith({bool? isSoundMuted, ShotSlowMotion? slowMotion}) =>
      ShotClipEdit(
        isSoundMuted: isSoundMuted ?? this.isSoundMuted,
        aspectRatio: aspectRatio,
        frameCenter: frameCenter,
        slowMotion: slowMotion ?? this.slowMotion,
      );

  /// 비율을 바꾸면 자동 자리부터
  ShotClipEdit withAspectRatio(ShotAspectRatio ratio) => ShotClipEdit(
    isSoundMuted: isSoundMuted,
    aspectRatio: ratio,
    slowMotion: slowMotion,
  );

  ShotClipEdit withFrameCenter(Offset center) => ShotClipEdit(
    isSoundMuted: isSoundMuted,
    aspectRatio: aspectRatio,
    frameCenter: center,
    slowMotion: slowMotion,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    if (isSoundMuted) _isSoundMutedKey: true,
    if (aspectRatio != ShotAspectRatio.original)
      _aspectRatioKey: aspectRatio.name,
    if (frameCenter case final Offset center)
      _frameCenterKey: <double>[center.dx, center.dy],
    if (slowMotion != ShotSlowMotion.off) _slowMotionKey: slowMotion.name,
  };

  /// 없거나 읽을 수 없는 값은 기본값
  factory ShotClipEdit.fromJson(Object? json) => json is Map
      ? ShotClipEdit(
          isSoundMuted: json[_isSoundMutedKey] == true,
          aspectRatio:
              ShotAspectRatio.values.asNameMap()[json[_aspectRatioKey]] ??
              ShotAspectRatio.original,
          frameCenter: TrajectoryPoint.offsetFromJson(json[_frameCenterKey]),
          slowMotion:
              ShotSlowMotion.values.asNameMap()[json[_slowMotionKey]] ??
              ShotSlowMotion.off,
        )
      : none;

  @override
  bool operator ==(Object other) =>
      other is ShotClipEdit &&
      other.isSoundMuted == isSoundMuted &&
      other.aspectRatio == aspectRatio &&
      other.frameCenter == frameCenter &&
      other.slowMotion == slowMotion;

  @override
  int get hashCode =>
      Object.hash(isSoundMuted, aspectRatio, frameCenter, slowMotion);
}
