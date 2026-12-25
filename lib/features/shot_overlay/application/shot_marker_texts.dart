import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';

/// 표식·수치 표기 (기록 탭·영상 위 라벨 공용): 단위 기호, 거리·비행 시간 라벨
abstract final class ShotMarkerTexts {
  /// 단위 > 숫자 뒤 기호 (150m, 165yd)
  static String toUnitSymbol(DistanceUnit unit) => switch (unit) {
    DistanceUnit.meter => 'm',
    DistanceUnit.yard => 'yd',
  };

  /// 거리 > 보여 줄 단위의 정수 라벨 (150m)
  static String toDistanceLabel(
    FlightDistance distance,
    DistanceUnit displayUnit,
  ) =>
      '${distance.distanceIn(displayUnit).round()}${toUnitSymbol(displayUnit)}';

  /// 올라가는 중인 비거리 (progress 0..1, 1이면 toDistanceLabel과 같음)
  static String toCountedDistanceLabel(
    FlightDistance distance,
    DistanceUnit displayUnit,
    double progress,
  ) =>
      '${(distance.distanceIn(displayUnit).round() * progress).round()}'
      '${toUnitSymbol(displayUnit)}';

  /// 비행 시간 > 소수 한 자리 초 숫자 (5.6)
  static String toFlightSecondsText(Duration flightTime) =>
      (flightTime.inMicroseconds / Duration.microsecondsPerSecond)
          .toStringAsFixed(1);

  /// 영상 위 타깃 라벨 글자 (라벨 없음·거리 미입력이면 null)
  static String? toTargetLabelText(
    TargetMarkerLabel label, {
    required FlightDistance? distance,
    required DistanceUnit displayUnit,
    required String targetText,
  }) => switch (label) {
    TargetMarkerLabel.none => null,
    TargetMarkerLabel.target => targetText,
    TargetMarkerLabel.distance =>
      distance == null ? null : toDistanceLabel(distance, displayUnit),
  };
}
