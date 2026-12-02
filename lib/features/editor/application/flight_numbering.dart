import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 타구 번호: 스크러버 눈금·동작 줄·알림이 같은 번호를 씀 (1부터, 표시 시각이 있는 타구만 시간순)
abstract final class FlightNumbering {
  /// 타구 번호(1부터), 표시 시각이 없는 빈 타구면 null
  static int? numberOf(List<BallFlight> flights, int flightIndex) {
    if (flightIndex < 0 || flightIndex >= flights.length) return null;
    if (flights[flightIndex].markerTime == null) return null;
    int number = 1;
    for (int index = 0; index < flightIndex; index++) {
      if (flights[index].markerTime != null) number++;
    }
    return number;
  }

  /// 번호 > 이름 ("타구 2")
  static String toName(int number) => '타구 $number';
}
