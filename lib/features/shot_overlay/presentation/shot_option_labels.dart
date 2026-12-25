import 'package:ballpen_shot/features/shot_overlay/domain/shot_marker_settings.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 표식·스코어 옵션 값 > 화면 언어의 선택지 이름
abstract final class ShotOptionLabels {
  static String toShapeLabel(AppLocalizations texts, TargetMarkerShape shape) =>
      switch (shape) {
        TargetMarkerShape.none => texts.commonNone,
        TargetMarkerShape.ring => texts.editorMarkerRing,
        TargetMarkerShape.bullseye => texts.editorMarkerBullseye,
        TargetMarkerShape.flag => texts.editorMarkerFlag,
        TargetMarkerShape.pin => texts.editorMarkerPin,
        TargetMarkerShape.cross => texts.editorMarkerCross,
      };

  static String toLabelKindLabel(
    AppLocalizations texts,
    TargetMarkerLabel label,
  ) => switch (label) {
    TargetMarkerLabel.none => texts.commonNone,
    TargetMarkerLabel.target => texts.videoTargetLabel,
    TargetMarkerLabel.distance => texts.editorTargetLabelDistance,
  };

  static String toLabelStyleLabel(
    AppLocalizations texts,
    TargetLabelStyle style,
  ) => switch (style) {
    TargetLabelStyle.bubble => texts.editorLabelBubble,
    TargetLabelStyle.plain => texts.editorLabelPlain,
  };

  static String toUnitLabel(AppLocalizations texts, DistanceUnit unit) =>
      switch (unit) {
        DistanceUnit.meter => texts.unitMeter,
        DistanceUnit.yard => texts.unitYard,
      };

  static String toStyleLabel(AppLocalizations texts, ScorecardStyle style) =>
      switch (style) {
        ScorecardStyle.band => texts.editorScorecardBand,
        ScorecardStyle.card => texts.editorScorecardCard,
        ScorecardStyle.board => texts.editorScorecardBoard,
      };

  static String toPlacementLabel(
    AppLocalizations texts,
    ScorecardPlacement placement,
  ) => switch (placement) {
    ScorecardPlacement.top => texts.editorScorecardTop,
    ScorecardPlacement.bottom => texts.editorScorecardBottom,
  };
}
