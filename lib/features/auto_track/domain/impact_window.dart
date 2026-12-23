import 'dart:math' as math;

import 'foot_roi_settings.dart';
import 'impact_sound_finder.dart';

/// 임팩트 후보 하나의 프레임 구간 (영상 프레임 번호, 양 끝 포함, 일정 간격)
class ImpactWindow {
  const ImpactWindow({
    required this.impactSeconds,
    required this.firstFrame,
    required this.previousEndFrame,
    required this.laterStartFrame,
    required this.lastFrame,
    this.frameStride = 1,
  });

  final double impactSeconds;
  final int firstFrame;
  // 임팩트 전 구간의 끝: 정렬 기준 프레임
  final int previousEndFrame;
  // 임팩트 뒤 구간의 시작
  final int laterStartFrame;
  final int lastFrame;
  // 고fps 영상에서 건너 읽는 간격 (구간당 프레임 수와 메모리를 30fps 수준으로 유지)
  final int frameStride;

  int get frameCount => (lastFrame - firstFrame) ~/ frameStride + 1;

  /// 구간에서 읽는 영상 프레임 번호
  List<int> get frames => <int>[
    for (int position = 0; position < frameCount; position++) frameAt(position),
  ];

  /// 구간 안 순서 > 영상 프레임 번호
  int frameAt(int position) => firstFrame + position * frameStride;

  /// 영상 프레임 번호 > 가장 가까운 구간 안 순서 (구간 밖은 음수나 개수 이상)
  int positionOf(int frame) => ((frame - firstFrame) / frameStride).round();

  /// 타구음 > 큰 순 상위 후보 > 타구 간 최소 간격 안에서는 가장 큰 소리만 > 시간순 프레임 구간
  static List<ImpactWindow> fromSounds({
    required List<SoundTransient> transients,
    required double framesPerSecond,
    required int totalFrameCount,
    double videoStartSeconds = 0,
  }) => <ImpactWindow>[
    for (final double time in _selectImpactTimes(transients))
      // 소리 시각 > 영상 시간축
      ?_fromTime(time - videoStartSeconds, framesPerSecond, totalFrameCount),
  ];

  /// 타구 간 최소 간격 때문에 빠진 타구음 중 가장 큰 것 1개의 프레임 구간 (없으면 빈 목록)
  /// 큰 잡음 하나가 실제 타구음을 밀어낸 경우의 재시도용, 1개만 보는 이유는 분석 시간 (#380)
  static List<ImpactWindow> fromSuppressedSounds({
    required List<SoundTransient> transients,
    required double framesPerSecond,
    required int totalFrameCount,
    double videoStartSeconds = 0,
  }) {
    final Set<double> used = _selectImpactTimes(transients).toSet();
    // 소리 크기 순: 영상 밖이라 구간이 안 나오는 소리는 건너뜀
    for (final double time in rankSoundTimes(transients)) {
      if (used.contains(time)) continue;
      final ImpactWindow? window = _fromTime(
        time - videoStartSeconds,
        framesPerSecond,
        totalFrameCount,
      );
      if (window != null) return <ImpactWindow>[window];
    }
    return const <ImpactWindow>[];
  }

  /// 한 타구 간격 안의 작은 소리는 뒤따르는 동작·카메라 이동에서 사라짐을 만들어 오검출이 됨
  static List<double> _selectImpactTimes(List<SoundTransient> transients) {
    final List<double> ranked = rankSoundTimes(transients);
    final List<double> swings = <double>[];
    for (final double time in ranked) {
      if (_isClear(swings, time, FootRoiSettings.minimumSwingIntervalSeconds)) {
        swings.add(time);
      }
    }
    return swings..sort();
  }

  /// 타구음 후보 > 큰 순 상위 6개 시각 (0.3초 안 중복 제외, 소리 크기 순)
  static List<double> rankSoundTimes(List<SoundTransient> transients) {
    final List<SoundTransient> loudest = List<SoundTransient>.of(transients)
      ..sort(
        (SoundTransient first, SoundTransient second) =>
            second.peakRatio.compareTo(first.peakRatio),
      );
    final List<double> ranked = <double>[];
    for (final SoundTransient transient in loudest) {
      if (ranked.length >= FootRoiSettings.maximumSoundCandidates) break;
      if (_isClear(
        ranked,
        transient.timeSeconds,
        FootRoiSettings.soundDedupeSeconds,
      )) {
        ranked.add(transient.timeSeconds);
      }
    }
    return ranked;
  }

  static bool _isClear(List<double> kept, double time, double gapSeconds) =>
      kept.every((double other) => (other - time).abs() >= gapSeconds);

  /// 시각 > 프레임 구간 (영상 끝에 걸려 전후 프레임이 모자라면 null)
  static ImpactWindow? _fromTime(
    double impactSeconds,
    double framesPerSecond,
    int totalFrameCount,
  ) {
    int toFrame(double offsetSeconds) =>
        ((impactSeconds + offsetSeconds) * framesPerSecond).round();
    final int firstFrame = math.max(
      0,
      toFrame(FootRoiSettings.beforeImpactStartSeconds),
    );
    final int stride = math.max(
      1,
      (framesPerSecond / FootRoiSettings.sampledFramesPerSecond).round(),
    );
    // 경계를 읽는 간격에 맞춤
    int snapDown(int frame) =>
        firstFrame + ((frame - firstFrame) / stride).floor() * stride;
    final int previousEndFrame = snapDown(
      toFrame(FootRoiSettings.beforeImpactEndSeconds),
    );
    final int laterStartFrame = snapDown(
      toFrame(FootRoiSettings.afterImpactStartSeconds) + stride - 1,
    );
    final int lastFrame = snapDown(
      math.min(
        totalFrameCount - 1,
        toFrame(FootRoiSettings.afterImpactEndSeconds),
      ),
    );
    if ((previousEndFrame - firstFrame) ~/ stride + 1 <
            FootRoiSettings.minimumWindowFrames ||
        (lastFrame - laterStartFrame) ~/ stride + 1 <
            FootRoiSettings.minimumWindowFrames) {
      return null;
    }
    return ImpactWindow(
      impactSeconds: impactSeconds,
      firstFrame: firstFrame,
      previousEndFrame: previousEndFrame,
      laterStartFrame: laterStartFrame,
      lastFrame: lastFrame,
      frameStride: stride,
    );
  }
}
