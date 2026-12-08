import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';

/// 표식 문구 원본 (기록 탭·영상 위 라벨 공용): 모양·라벨·단위 이름, 거리 라벨
abstract final class ShotMarkerTexts {
  // 영상 위 타깃 글자 라벨
  static const String targetLabel = '타깃';

  /// 모양 > 기록 탭 선택지 이름
  static String toShapeLabel(TargetMarkerShape shape) => switch (shape) {
    TargetMarkerShape.none => '없음',
    TargetMarkerShape.ring => '고리',
    TargetMarkerShape.bullseye => '과녁',
    TargetMarkerShape.flag => '깃발',
    TargetMarkerShape.pin => '핀',
    TargetMarkerShape.cross => '십자',
  };

  /// 라벨 종류 > 선택지 이름
  static String toLabelKindLabel(TargetMarkerLabel label) => switch (label) {
    TargetMarkerLabel.none => '없음',
    TargetMarkerLabel.target => targetLabel,
    TargetMarkerLabel.distance => '거리',
  };

  /// 라벨 모양 > 선택지 이름
  static String toLabelStyleLabel(TargetLabelStyle style) => switch (style) {
    TargetLabelStyle.bubble => '말풍선',
    TargetLabelStyle.plain => '글자만',
  };

  /// 단위 > 선택지 이름
  static String toUnitLabel(DistanceUnit unit) => switch (unit) {
    DistanceUnit.meter => '미터',
    DistanceUnit.yard => '야드',
  };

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

  /// 영상 위 타깃 라벨 글자 (라벨 없음·거리 미입력이면 null)
  static String? toTargetLabelText(
    TargetMarkerLabel label, {
    required FlightDistance? distance,
    required DistanceUnit displayUnit,
  }) => switch (label) {
    TargetMarkerLabel.none => null,
    TargetMarkerLabel.target => targetLabel,
    TargetMarkerLabel.distance =>
      distance == null ? null : toDistanceLabel(distance, displayUnit),
  };
}
