import 'dart:math' as math;

/// 분석 기준값: 초 단위 정의 x fps > 프레임 수 (30·60·120·240fps 공통)
/// 거친 탐색은 일정 간격 표본, 촘촘한 탐색은 전 프레임
class AnalysisSettings {
  const AnalysisSettings._({
    required this.framesPerSecond,
    required this.coarseIntervalSeconds,
    required this.minimumRestWindowCount,
    required this.coarseDepartureHoldFrames,
    required this.departureHoldFrames,
    required this.trackWindowFrames,
    required this.fullTrackPointCount,
    required this.trackSeedFrames,
    required this.maximumMissedTrackFrames,
    required this.audioMatchSeconds,
  });

  /// fps와 영상 길이 > 기준값. 거친 탐색 표본 수가 상한을 넘으면 간격을 늘림
  factory AnalysisSettings.fromVideo({
    required double framesPerSecond,
    required double durationSeconds,
  }) {
    final double coarseIntervalSeconds = math.max(
      baseCoarseIntervalSeconds,
      durationSeconds / maximumCoarseFrameCount,
    );
    final double restWindowSeconds = coarseIntervalSeconds * restWindowFrames;
    return AnalysisSettings._(
      framesPerSecond: framesPerSecond,
      coarseIntervalSeconds: coarseIntervalSeconds,
      minimumRestWindowCount: math.max(
        2,
        (minimumRestSeconds / restWindowSeconds).ceil(),
      ),
      coarseDepartureHoldFrames: math.max(
        2,
        (departureHoldSeconds / coarseIntervalSeconds).round(),
      ),
      departureHoldFrames: math.max(
        minimumDepartureHoldFrames,
        (departureHoldSeconds * framesPerSecond).round(),
      ),
      trackWindowFrames: (trackWindowSeconds * framesPerSecond).round().clamp(
        minimumTrackWindowFrames,
        maximumTrackWindowFrames,
      ),
      fullTrackPointCount: framesPerSecond < 45
          ? 4
          : (framesPerSecond < 90 ? 5 : 6),
      trackSeedFrames: math.max(5, (framesPerSecond / 12).round()),
      maximumMissedTrackFrames: math.max(2, (framesPerSecond / 30).round()),
      audioMatchSeconds: math.max(
        1.5 / framesPerSecond,
        minimumAudioMatchSeconds,
      ),
    );
  }

  // 거친 탐색 표본 간격 (초)
  static const double baseCoarseIntervalSeconds = 0.1;
  // 거친 탐색 표본 수 상한 (메모리 약 70MB)
  static const int maximumCoarseFrameCount = 300;
  // 정지 판정 창 하나의 거친 표본 수
  static const int restWindowFrames = 3;
  // 공으로 인정할 최소 정지 시간 (초)
  static const double minimumRestSeconds = 0.6;
  // 사라진 상태가 이어져야 하는 시간 (초)
  static const double departureHoldSeconds = 0.25;
  static const int minimumDepartureHoldFrames = 4;
  // 발사 궤적 탐색 창 (초)과 프레임 수 범위
  static const double trackWindowSeconds = 0.25;
  static const int minimumTrackWindowFrames = 6;
  static const int maximumTrackWindowFrames = 40;
  // 궤적 인정 최소 점 수 (3점은 디봇·클럽 조각이 우연히 맞는 경우가 있음)
  static const int minimumTrackPointCount = 4;
  // 타구음 허용 오차 하한 (초)
  static const double minimumAudioMatchSeconds = 0.04;

  final double framesPerSecond;
  final double coarseIntervalSeconds;
  // 공으로 인정할 최소 정지 창 수
  final int minimumRestWindowCount;
  // 거친 탐색에서 사라짐이 이어져야 하는 표본 수
  final int coarseDepartureHoldFrames;
  final int departureHoldFrames;
  final int trackWindowFrames;
  // 궤적 점수 만점 점 수
  final int fullTrackPointCount;
  // 궤적 시작점을 찾는 초반 프레임 수
  final int trackSeedFrames;
  // 궤적 중간에 놓쳐도 되는 연속 프레임 수
  final int maximumMissedTrackFrames;
  final double audioMatchSeconds;

  double get frameSeconds => 1 / framesPerSecond;
}
