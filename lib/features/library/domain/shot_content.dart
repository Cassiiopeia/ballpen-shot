import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 샷 편집 내용: 타구별 궤적, 스타일(영상 단위로 하나), 프리셋 선택, 좌우 반전, 부가 요소(표식), 자르기 구간
@immutable
class ShotContent {
  /// points를 주면 타구 하나짜리 내용 (flights가 있으면 flights 우선)
  ShotContent({
    List<TrajectoryPoint> points = const <TrajectoryPoint>[],
    List<BallFlight>? flights,
    required this.style,
    this.selectedPresetId,
    this.isMirrored = false,
    this.overlay = ShotOverlay.none,
    this.trim,
    this.isTrimAuto = false,
  }) : flights = List<BallFlight>.unmodifiable(
         flights ??
             <BallFlight>[if (points.isNotEmpty) BallFlight(points: points)],
       );

  // JSON 키 (points 키는 BallFlight.pointsKey 공용, 타구 하나만 알던 형식과의 호환용)
  static const String _flightsKey = 'flights';
  static const String _styleKey = 'style';
  static const String _selectedPresetIdKey = 'selectedPresetId';
  static const String _isMirroredKey = 'isMirrored';
  static const String _overlayKey = 'overlay';
  static const String _trimKey = 'trim';
  static const String _isTrimAutoKey = 'isTrimAuto';

  /// 임팩트 시각 순서 유지
  final List<BallFlight> flights;
  final TrajectoryStyle style;

  /// 스타일을 직접 바꿨으면 null
  final String? selectedPresetId;
  final bool isMirrored;
  final ShotOverlay overlay;

  /// 남길 구간 (null: 영상 전체)
  final ShotTrimRange? trim;

  /// 구간을 고른 타구에서 자동으로 정함 (손잡이를 끌면 false, trim이 없으면 뜻 없음)
  final bool isTrimAuto;

  /// 첫 타구의 점 (타구가 없으면 빈 목록)
  List<TrajectoryPoint> get points =>
      flights.isEmpty ? const <TrajectoryPoint>[] : flights.first.points;

  /// 저장 대상 비교: 타구별 궤적, 스타일, 좌우 반전, 부가 요소, 자르기 구간과 자동 여부 (프리셋 선택 표시는 제외)
  bool hasSameEditAs(ShotContent other) =>
      listEquals(flights, other.flights) &&
      style == other.style &&
      isMirrored == other.isMirrored &&
      overlay == other.overlay &&
      trim == other.trim &&
      isTrimAuto == other.isTrimAuto;

  /// 저장 대상 비교에서 자동 예측 꼬리는 제외 (열 때마다 다시 붙으므로 사용자 편집이 아님, #385)
  bool hasSameUserEditAs(ShotContent other) =>
      _withoutAutoTails().hasSameEditAs(other._withoutAutoTails());

  ShotContent _withoutAutoTails() => copyWith(
    flights: <BallFlight>[
      for (final BallFlight flight in flights) flight.withoutAutoTail(),
    ],
  );

  /// 타구 목록에서 before와 같은 타구를 after로 바꾼 목록 (없으면 같은 내용)
  static List<BallFlight> replaceFlight(
    List<BallFlight> flights,
    BallFlight before,
    BallFlight after,
  ) => <BallFlight>[
    for (final BallFlight flight in flights) flight == before ? after : flight,
  ];

  /// 타구·스타일만 바꾼 내용 (프리셋 선택·좌우 반전·부가 요소·자르기 구간과 자동 여부는 그대로)
  ShotContent copyWith({List<BallFlight>? flights, TrajectoryStyle? style}) =>
      ShotContent(
        flights: flights ?? this.flights,
        style: style ?? this.style,
        selectedPresetId: selectedPresetId,
        isMirrored: isMirrored,
        overlay: overlay,
        trim: trim,
        isTrimAuto: isTrimAuto,
      );

  /// presetId: 고른 프리셋, 직접 고친 선이면 null
  ShotContent withStyle(TrajectoryStyle style, String? presetId) => ShotContent(
    flights: flights,
    style: style,
    selectedPresetId: presetId,
    isMirrored: isMirrored,
    overlay: overlay,
    trim: trim,
  );

  /// flights와 함께 첫 타구의 점을 points에도 기록 (타구 하나만 읽는 이전 버전이 열 수 있게)
  Map<String, Object?> toJson() => <String, Object?>{
    _flightsKey: <Object?>[
      for (final BallFlight flight in flights) flight.toJson(),
    ],
    BallFlight.pointsKey: <Object?>[
      for (final TrajectoryPoint point in points) point.toJson(),
    ],
    _styleKey: style.toJson(),
    _selectedPresetIdKey: selectedPresetId,
    _isMirroredKey: isMirrored,
    if (!overlay.isNone) _overlayKey: overlay.toJson(),
    if (trim case final ShotTrimRange trim) _trimKey: trim.toJson(),
    if (trim != null && isTrimAuto) _isTrimAutoKey: true,
  };

  /// JSON > 편집 내용 (읽을 수 없는 점은 건너뜀, 빠진 값은 기본값, 점은 시간순 정렬)
  /// flights가 없는 이전 형식은 points를 타구 하나로 읽음, overlay가 없으면 부가 요소 모두 꺼짐, trim이 없으면 전체
  factory ShotContent.fromJson(Map<Object?, Object?> json) {
    final Object? flightValues = json[_flightsKey];
    final Object? pointValues = json[BallFlight.pointsKey];
    final Object? selectedPresetIdValue = json[_selectedPresetIdKey];
    final List<BallFlight> flights = flightValues is List
        ? <BallFlight>[
            for (final Object? flightValue in flightValues)
              ?BallFlight.fromJson(flightValue),
          ]
        : <BallFlight>[
            if (BallFlight.fromJson(<Object?, Object?>{
                  BallFlight.pointsKey: pointValues,
                })
                case final BallFlight legacyFlight
                when legacyFlight.points.isNotEmpty)
              legacyFlight,
          ];
    return ShotContent(
      flights: <BallFlight>[
        for (final BallFlight flight in flights)
          if (flight.points.isNotEmpty) flight,
      ],
      style: TrajectoryStyle.fromJson(json[_styleKey]),
      selectedPresetId: selectedPresetIdValue is String
          ? selectedPresetIdValue
          : null,
      isMirrored: json[_isMirroredKey] == true,
      overlay: ShotOverlay.fromJson(json[_overlayKey]),
      trim: ShotTrimRange.fromJson(json[_trimKey]),
      isTrimAuto: json[_isTrimAutoKey] == true,
    );
  }
}
