import 'ball_model_settings.dart';
import 'flight_chain_summary.dart';

/// 공 사건 하나의 신호: 이탈 프레임, 정지 점수, 소리 점수(이탈 시각을 덮는 타구음 후보 최고), 비행 연쇄 요약
/// 잔존 확인을 통과한 사건만 들어옴 (R)
class BallModelEvent {
  const BallModelEvent({
    required this.departureFrame,
    required this.restScore,
    required this.soundScore,
    required this.flight,
  });

  final int departureFrame;
  final double restScore;
  final double soundScore;
  final FlightChainSummary flight;

  bool get hasSound => soundScore >= BallModelSettings.soundConfirmScore;
  bool get hasFlight => flight.hasFlight;
}

/// 판정 3단: confirmed 자동 확정, possible 사용자 선택 후보, rejected 버림
enum BallModelVerdict { confirmed, possible, rejected }

/// 규칙 D 판정 (m5_common.decide_video, 비행만으로 확정하지 않음): R + 소리 > 확정 / R + 비행 필터 통과(소리 없음) > 후보 / 나머지 버림
/// 순위 (소리, 비행, 소리 점수, 정지 점수) 순, 같은 스윙(15프레임) 안에서는 확정 1개, 후보는 확정·다른 후보 근처면 버림
abstract final class BallModelShotDecider {
  static Map<BallModelEvent, BallModelVerdict> decide(
    List<BallModelEvent> events,
  ) {
    final List<BallModelEvent> ranked = List<BallModelEvent>.of(events)
      ..sort(_compareRank);
    final List<BallModelEvent> confirmed = <BallModelEvent>[];
    final List<BallModelEvent> unconfirmed = <BallModelEvent>[];
    for (final BallModelEvent event in ranked) {
      if (!event.hasSound) {
        unconfirmed.add(event);
      } else if (_isApartFromAll(event, confirmed)) {
        confirmed.add(event);
      }
    }
    final Map<BallModelEvent, BallModelVerdict> verdicts =
        <BallModelEvent, BallModelVerdict>{
          for (final BallModelEvent event in events)
            event: BallModelVerdict.rejected,
        };
    for (final BallModelEvent event in confirmed) {
      verdicts[event] = BallModelVerdict.confirmed;
    }
    // 후보: 비행 연쇄가 후보 필터 통과 + 확정·이미 고른 후보와 다른 스윙
    final List<BallModelEvent> possible = <BallModelEvent>[];
    for (final BallModelEvent event in unconfirmed) {
      if (event.flight.isCandidateFlight &&
          _isApartFromAll(event, confirmed) &&
          _isApartFromAll(event, possible)) {
        possible.add(event);
        verdicts[event] = BallModelVerdict.possible;
      }
    }
    return verdicts;
  }

  /// 소리 점수 높은 창부터 모으는 중에 판정이 끝난 확정 사건 (#314, 비행 추적 전 사건만)
  /// 판정은 순위가 더 높은 사건에만 좌우됨 > 남은 창보다 소리 점수가 높으면 확정이 바뀌지 않음
  /// highestRemainingSoundScore: 남은 창의 최고 소리 점수 (null = 남은 창 없음), 같은 점수는 정지 점수로 순위가 갈려 제외
  static Set<BallModelEvent> findSettledConfirmed(
    List<BallModelEvent> events, {
    required double? highestRemainingSoundScore,
  }) {
    final Map<BallModelEvent, BallModelVerdict> verdicts = decide(events);
    return <BallModelEvent>{
      for (final BallModelEvent event in events)
        if (verdicts[event] == BallModelVerdict.confirmed &&
            (highestRemainingSoundScore == null ||
                event.soundScore > highestRemainingSoundScore))
          event,
    };
  }

  /// 큰 순: 소리 있음 > 비행 있음 > 소리 점수 > 정지 점수
  static int _compareRank(BallModelEvent first, BallModelEvent second) {
    if (first.hasSound != second.hasSound) return first.hasSound ? -1 : 1;
    if (first.hasFlight != second.hasFlight) return first.hasFlight ? -1 : 1;
    final int bySound = second.soundScore.compareTo(first.soundScore);
    return bySound != 0 ? bySound : second.restScore.compareTo(first.restScore);
  }

  static bool _isApartFromAll(
    BallModelEvent event,
    List<BallModelEvent> kept,
  ) => kept.every(
    (BallModelEvent other) =>
        (event.departureFrame - other.departureFrame).abs() >
        BallModelSettings.sameSwingFrames,
  );
}
