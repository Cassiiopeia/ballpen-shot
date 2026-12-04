import 'rest_ball_event_finder.dart';

/// 같은 사건 식별 (원본 m5_common.round_key): 이탈 프레임 + 위치 4px 격자
class BallModelEventKey {
  const BallModelEventKey(this.departureFrame, this.gridX, this.gridY);

  factory BallModelEventKey.of(RestBallEvent event) => BallModelEventKey(
    event.departureFrame,
    (event.x / gridPixels).round(),
    (event.y / gridPixels).round(),
  );

  // 위치 격자 한 칸 (원본 px)
  static const double gridPixels = 4;

  final int departureFrame;
  final int gridX;
  final int gridY;

  @override
  bool operator ==(Object other) =>
      other is BallModelEventKey &&
      other.departureFrame == departureFrame &&
      other.gridX == gridX &&
      other.gridY == gridY;

  @override
  int get hashCode => Object.hash(departureFrame, gridX, gridY);
}

/// 사건 소리 점수 (원본 m5_common.sound_support): 이탈이 후보 허용 범위(-0.2s ~ +0.3s) 안인 타구음 후보 최고 점수, 없으면 0
abstract final class BallModelSoundSupport {
  static double scoreOf(
    int departureFrame,
    List<double> soundSeconds,
    List<double> soundScores,
    double framesPerSecond,
  ) {
    double best = 0;
    for (int index = 0; index < soundSeconds.length; index++) {
      final ({int first, int last}) range =
          RestBallEventFinder.findAllowedDepartureRange(
            (soundSeconds[index] * framesPerSecond).round(),
            framesPerSecond,
          );
      if (range.first <= departureFrame &&
          departureFrame <= range.last &&
          soundScores[index] > best) {
        best = soundScores[index];
      }
    }
    return best;
  }
}
