import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_accent_timing.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_bounce.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_visible_range.dart';

/// 그릴 선 하나 (타구가 없는 미리보기 곡선도 같은 형태)
@immutable
class TrajectoryLine {
  const TrajectoryLine({
    required this.curve,
    this.cameraMotion,
    this.visibleUntil,
    this.isLandingEnd = true,
    this.bounceSamples = const <Offset>[],
  });

  final TrajectoryCurve curve;

  // 착지 뒤 튐 선 표본, 곡선과 같은 좌표 (빈 목록 = 튐 없음, #241)
  final List<Offset> bounceSamples;

  // 곡선 표본 좌표의 카메라 움직임 (null: 화면 좌표 그대로)
  final CameraMotionTrack? cameraMotion;

  // 이 시각부터 숨김 (#177 장면 컷, null = 끝까지)
  final Duration? visibleUntil;

  // 끝을 착지로 볼 수 있음 (false면 착지 자리·착지 효과 생략)
  final bool isLandingEnd;
}

/// 선을 보는 순간
sealed class TrajectoryMoment {
  const TrajectoryMoment();
}

/// 재생 중인 화면과 저장 영상의 한 장
final class PlayingMoment extends TrajectoryMoment {
  const PlayingMoment({
    required this.drawTime,
    required this.isFullPathVisible,
    this.sceneTime,
  });

  final Duration drawTime;
  final bool isFullPathVisible;

  // 좌표를 맞출 장면의 시각: 정지 장면 위에 선을 그려 갈 때 (null: drawTime 의 장면)
  final Duration? sceneTime;
}

/// 정지 사진 위의 선 전체 (보관함 칸): 그리기 시각 0초, 좌표는 사진의 영상 시각
final class StillMoment extends TrajectoryMoment {
  const StillMoment({this.photoTime});

  // null: 기본 장면 (0초 좌표)
  final Duration? photoTime;
}

/// 한 순간에 그릴 내용
@immutable
class TrajectoryFrame {
  const TrajectoryFrame({
    required this.drawTime,
    required this.samples,
    required this.visibleRange,
    required this.isHeadFlying,
    required this.isLandingMarkerShown,
    required this.landingEffectProgress,
    this.bounceSamples = const <Offset>[],
  });

  // 지금 보이는 튐 선, 그 장면의 화면 좌표
  final List<Offset> bounceSamples;

  // 선 위 움직임(잔상, 흐름, 머리 효과)의 기준 시각
  final Duration drawTime;

  // 그 장면의 화면 좌표 (정규화)
  final List<Offset> samples;

  // 보이는 구간, null: 선은 사라지고 착지 효과만 남음
  final ({double start, double end})? visibleRange;

  // 머리가 날아가는 중 (빛·불꽃 머리 효과 대상)
  final bool isHeadFlying;
  final bool isLandingMarkerShown;

  // 착지 효과 진행값 0..1 (null: 효과 없음)
  final double? landingEffectProgress;
}

/// 마지막으로 옮긴 시각의 좌표 표본 (선 하나에 하나, 같은 시각 다시 그리기는 재사용)
class TrajectoryFrameSampleCache {
  Duration? _time;
  List<Offset> _samples = const <Offset>[];

  List<Offset> _samplesAt(TrajectoryLine line, Duration time) {
    final CameraMotionTrack? motion = line.cameraMotion;
    if (motion == null) return line.curve.samples;
    if (time != _time) {
      _time = time;
      _samples = motion.toFramePositions(line.curve.samples, time);
    }
    return _samples;
  }
}

/// 선 + 스타일 + 순간 > 그릴 내용: 편집 화면, 저장 영상, 보관함 칸이 함께 쓰는 판단 지점
abstract final class TrajectoryFrameResolver {
  /// 타구 > 재생·저장용 선 (isLandingHidden: 착지 자리와 착지 효과를 모두 숨김)
  static TrajectoryLine lineOf(
    BallFlight flight, {
    bool isLandingHidden = false,
  }) => TrajectoryLine(
    curve: flight.curve,
    cameraMotion: flight.cameraMotion,
    visibleUntil: flight.visibleUntil,
    isLandingEnd: !isLandingHidden && flight.isLandingEnd,
    bounceSamples: isLandingHidden ? const <Offset>[] : flight.bounceSamples,
  );

  /// 타구 > 정지 사진 위의 선 (장면 컷 숨김 없음)
  /// 사진이 첫 장면인데 카메라가 따라 움직였으면 착지 링이 엉뚱한 곳이라 생략
  static TrajectoryLine stillLineOf(BallFlight flight, Duration? photoTime) {
    final bool isLandingEnd =
        flight.isLandingEnd &&
        (photoTime != null || flight.isLandingSameInThumbnail);
    return TrajectoryLine(
      curve: flight.curve,
      cameraMotion: flight.cameraMotion,
      isLandingEnd: isLandingEnd,
      bounceSamples: isLandingEnd ? flight.bounceSamples : const <Offset>[],
    );
  }

  /// 그릴 것이 없으면 null (빈 곡선, 숨김 시각 뒤, 보이는 구간과 착지 효과 모두 없음)
  static TrajectoryFrame? resolve(
    TrajectoryLine line,
    TrajectoryStyle style,
    TrajectoryMoment moment,
    TrajectoryFrameSampleCache cache,
  ) {
    final (
      Duration drawTime,
      Duration sampleTime,
      bool isFullPathVisible,
    ) = switch (moment) {
      PlayingMoment(
        :final drawTime,
        :final isFullPathVisible,
        :final sceneTime,
      ) =>
        (drawTime, sceneTime ?? drawTime, isFullPathVisible),
      StillMoment(:final photoTime) => (
        Duration.zero,
        photoTime ?? Duration.zero,
        true,
      ),
    };
    final TrajectoryCurve curve = line.curve;
    final Duration? hiddenTime = line.visibleUntil;
    if (curve.isEmpty || (hiddenTime != null && drawTime >= hiddenTime)) {
      return null;
    }
    final ({double start, double end})? visibleRange = isFullPathVisible
        ? (start: 0.0, end: 1.0)
        : TrajectoryVisibleRange.at(curve: curve, style: style, time: drawTime);
    final double? landingEffectProgress =
        TrajectoryAccentTiming.landingProgressAt(
          curve,
          style.landingEffect,
          drawTime,
          isLandingEnd: line.isLandingEnd,
        );
    if (visibleRange == null && landingEffectProgress == null) return null;
    return TrajectoryFrame(
      drawTime: drawTime,
      samples: cache._samplesAt(line, sampleTime),
      visibleRange: visibleRange,
      isHeadFlying:
          !isFullPathVisible &&
          TrajectoryAccentTiming.isHeadFlying(curve, drawTime),
      // 착지 자리 흰 원: 직접 고른 때만, 머리가 끝까지 온 뒤, 끝이 착지인 선
      isLandingMarkerShown:
          style.landingEffect == TrajectoryLandingEffect.marker &&
          visibleRange != null &&
          visibleRange.end >= 1 &&
          line.isLandingEnd,
      landingEffectProgress: landingEffectProgress,
      // 튐: 머리가 착지까지 온 뒤
      bounceSamples: visibleRange != null && visibleRange.end >= 1
          ? _bounceSamplesAt(
              line,
              drawTime: drawTime,
              sampleTime: sampleTime,
              isFullPathVisible: isFullPathVisible,
            )
          : const <Offset>[],
    );
  }

  /// 착지 뒤 지난 시간만큼의 튐 선 (전체 보기는 전부), 그 장면의 화면 좌표
  static List<Offset> _bounceSamplesAt(
    TrajectoryLine line, {
    required Duration drawTime,
    required Duration sampleTime,
    required bool isFullPathVisible,
  }) {
    if (line.bounceSamples.isEmpty) return const <Offset>[];
    final double progress = isFullPathVisible
        ? 1
        : (drawTime - line.curve.endTime).inMicroseconds /
              TrajectoryBounce.duration.inMicroseconds;
    if (progress <= 0) return const <Offset>[];
    final List<Offset> shown = TrajectoryBounce.revealed(
      line.bounceSamples,
      progress,
    );
    return line.cameraMotion?.toFramePositions(shown, sampleTime) ?? shown;
  }
}
