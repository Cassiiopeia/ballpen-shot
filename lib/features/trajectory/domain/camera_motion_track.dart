import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/trajectory/domain/scene_transform.dart';

/// 한 시각의 카메라 움직임: 기준 프레임 > 그 시각 프레임 (먼 배경, 지면)
@immutable
class CameraMotionSample {
  const CameraMotionSample({
    required this.time,
    required this.far,
    required this.ground,
  });

  // JSON 키
  static const String _timeMicrosecondsKey = 't';
  static const String _farKey = 'far';
  static const String _groundKey = 'ground';

  final Duration time;
  final SceneTransform far;
  final SceneTransform ground;

  Map<String, Object?> toJson() => <String, Object?>{
    _timeMicrosecondsKey: time.inMicroseconds,
    _farKey: far.toJson(),
    _groundKey: ground.toJson(),
  };

  /// JSON > 표본 (읽을 수 없으면 null)
  static CameraMotionSample? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? timeMicroseconds = json[_timeMicrosecondsKey];
    final SceneTransform? far = SceneTransform.fromJson(json[_farKey]);
    final SceneTransform? ground = SceneTransform.fromJson(json[_groundKey]);
    if (timeMicroseconds is! num ||
        !timeMicroseconds.isFinite ||
        far == null ||
        ground == null) {
      return null;
    }
    return CameraMotionSample(
      time: Duration(microseconds: timeMicroseconds.round()),
      far: far,
      ground: ground,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CameraMotionSample &&
          other.time == time &&
          other.far == far &&
          other.ground == ground;

  @override
  int get hashCode => Object.hash(time, far, ground);
}

/// 타구 하나의 카메라 움직임 (#135): 점은 기준 프레임(첫 표본 시각) 좌표로 저장, 그릴 때 그 시각 프레임 좌표로 옮김
/// 점 높이로 층 고름: 층 경계 위 먼 배경, 경계 + 전환 폭 아래 지면, 사이는 섞음
/// 표본 사이는 보간, 표본 범위 밖은 양 끝 값 유지 (정합 실패 뒤는 마지막 믿을 수 있는 값 = 화면 고정)
@immutable
class CameraMotionTrack {
  CameraMotionTrack({
    required List<CameraMotionSample> samples,
    required this.layerSplitRatio,
  }) : assert(samples.isNotEmpty),
       samples = List<CameraMotionSample>.unmodifiable(
         List<CameraMotionSample>.of(samples)..sort(
           (CameraMotionSample first, CameraMotionSample second) =>
               first.time.compareTo(second.time),
         ),
       );

  // 먼 배경 > 지면 전환 폭 (정규화 높이)
  static const double layerBlendHeight = 0.2;
  // 프레임 > 기준 좌표 역변환: 반복 상한, 멈추는 남은 차이, 수치 미분 간격 (정규화 좌표)
  static const int _inverseIterationCount = 6;
  static const double _inverseTolerance = 1e-10;
  static const double _derivativeStep = 1e-4;

  // JSON 키
  static const String _samplesKey = 'samples';
  static const String _layerSplitRatioKey = 'layerSplitRatio';

  /// 시간순, 하나 이상
  final List<CameraMotionSample> samples;

  /// 층 경계 (정규화 높이): 추정한 쪽 설정값을 함께 저장
  final double layerSplitRatio;

  /// 기준 프레임 좌표 > time 프레임 좌표
  Offset toFramePosition(Offset referencePosition, Duration time) {
    final CameraMotionSample pose = poseAt(time);
    final double groundWeight = _groundWeightAt(referencePosition.dy);
    if (groundWeight >= 1) return pose.ground.apply(referencePosition);
    if (groundWeight <= 0) return pose.far.apply(referencePosition);
    return Offset.lerp(
      pose.far.apply(referencePosition),
      pose.ground.apply(referencePosition),
      groundWeight,
    )!;
  }

  /// 기준 프레임 좌표 목록 > time 프레임 좌표 목록
  List<Offset> toFramePositions(
    List<Offset> positions,
    Duration time,
  ) => <Offset>[
    for (final Offset position in positions) toFramePosition(position, time),
  ];

  /// time 프레임 좌표 > 기준 프레임 좌표 (층 섞기는 닫힌 꼴 역변환이 없음: 먼 배경 역변환에서 시작 > 뉴턴 반복)
  Offset toReferencePosition(Offset framePosition, Duration time) {
    final CameraMotionSample pose = poseAt(time);
    Offset referencePosition = pose.far.inverted.apply(framePosition);
    for (int round = 0; round < _inverseIterationCount; round++) {
      final Offset framed = toFramePosition(referencePosition, time);
      final Offset remaining = framePosition - framed;
      if (remaining.distance < _inverseTolerance) break;
      // 수치 미분 야코비안 (열: x, y 방향 변화)
      final Offset alongX =
          (toFramePosition(
                referencePosition + const Offset(_derivativeStep, 0),
                time,
              ) -
              framed) /
          _derivativeStep;
      final Offset alongY =
          (toFramePosition(
                referencePosition + const Offset(0, _derivativeStep),
                time,
              ) -
              framed) /
          _derivativeStep;
      final double determinant = alongX.dx * alongY.dy - alongY.dx * alongX.dy;
      if (determinant.abs() < 1e-12) break;
      referencePosition += Offset(
        (remaining.dx * alongY.dy - alongY.dx * remaining.dy) / determinant,
        (alongX.dx * remaining.dy - remaining.dx * alongX.dy) / determinant,
      );
    }
    return referencePosition;
  }

  /// 시각 > 그 시각 변환 (이웃 표본 보간, 범위 밖은 끝 값)
  CameraMotionSample poseAt(Duration time) {
    if (time <= samples.first.time) return samples.first;
    if (time >= samples.last.time) return samples.last;
    int lower = 0, upper = samples.length - 1;
    while (upper - lower > 1) {
      final int middle = (lower + upper) ~/ 2;
      if (samples[middle].time <= time) {
        lower = middle;
      } else {
        upper = middle;
      }
    }
    final CameraMotionSample before = samples[lower], after = samples[upper];
    final double t =
        (time - before.time).inMicroseconds /
        (after.time - before.time).inMicroseconds;
    return CameraMotionSample(
      time: time,
      far: SceneTransform.lerp(before.far, after.far, t),
      ground: SceneTransform.lerp(before.ground, after.ground, t),
    );
  }

  /// 기준 높이 > 지면 변환 비중 (0 먼 배경, 1 지면)
  double _groundWeightAt(double referenceY) =>
      ((referenceY - layerSplitRatio) / layerBlendHeight).clamp(0.0, 1.0);

  Map<String, Object?> toJson() => <String, Object?>{
    _layerSplitRatioKey: layerSplitRatio,
    _samplesKey: <Object?>[
      for (final CameraMotionSample sample in samples) sample.toJson(),
    ],
  };

  /// JSON > 카메라 움직임 (객체가 아니거나 읽을 수 있는 표본이 없으면 null = 화면 고정)
  static CameraMotionTrack? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? sampleValues = json[_samplesKey];
    final Object? layerSplitRatio = json[_layerSplitRatioKey];
    if (sampleValues is! List ||
        layerSplitRatio is! num ||
        !layerSplitRatio.isFinite) {
      return null;
    }
    final List<CameraMotionSample> samples = <CameraMotionSample>[
      for (final Object? sampleValue in sampleValues)
        ?CameraMotionSample.fromJson(sampleValue),
    ];
    if (samples.isEmpty) return null;
    return CameraMotionTrack(
      samples: samples,
      layerSplitRatio: layerSplitRatio.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CameraMotionTrack &&
          other.layerSplitRatio == layerSplitRatio &&
          listEquals(other.samples, samples);

  @override
  int get hashCode => Object.hash(layerSplitRatio, Object.hashAll(samples));
}
