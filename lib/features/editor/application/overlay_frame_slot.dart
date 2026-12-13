import 'package:flutter/foundation.dart';

/// 겹침 그림 한 장이 영상 위에 보이는 구간과, 그림을 그릴 때 쓰는 재생 시각
@immutable
class OverlayFrameSlot {
  const OverlayFrameSlot({
    required this.startTime,
    required this.endTime,
    required this.sampleTime,
  });

  final Duration startTime;
  final Duration endTime;

  /// 편집 화면의 궤적 그리기에 넘기는 영상 시각
  final Duration sampleTime;

  @override
  bool operator ==(Object other) =>
      other is OverlayFrameSlot &&
      other.startTime == startTime &&
      other.endTime == endTime &&
      other.sampleTime == sampleTime;

  @override
  int get hashCode => Object.hash(startTime, endTime, sampleTime);
}
