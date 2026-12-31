import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 샷 편집 내용: 타구별 궤적, 스타일(영상 단위로 하나), 프리셋 선택, 좌우 반전, 부가 요소(표식), 자르기 구간, 영상 편집(clipEdit)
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
    this.isTrimChosenByUser = false,
    this.clipEdit = ShotClipEdit.none,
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
  static const String _isTrimChosenByUserKey = 'isTrimChosenByUser';
  static const String _clipEditKey = 'clipEdit';

  /// 임팩트 시각 순서 유지
  final List<BallFlight> flights;
  final TrajectoryStyle style;

  /// 스타일을 직접 바꿨으면 null
  final String? selectedPresetId;
  final bool isMirrored;
  final ShotOverlay overlay;

  /// 남길 구간 (null: 영상 전체)
  final ShotTrimRange? trim;

  /// 구간을 고른 타구에서 자동으로 정함 (손잡이를 끌면 false, trim이 없으면 만들 구간이 없어 전체)
  final bool isTrimAuto;

  /// 사용자가 구간을 직접 정함(직접 자름, 전체로 되돌림): 분석 뒤 자동 자르기를 하지 않음
  final bool isTrimChosenByUser;

  /// 소리 끄기 같은 영상 자체 편집
  final ShotClipEdit clipEdit;

  /// 선이 그려진 타구가 있음 (점 2개부터 선): 직접 찍은 선이 있으면 '못 찾음'을 보이지 않음
  bool get hasDrawnLine =>
      flights.any((BallFlight flight) => flight.points.length >= 2);

  /// 첫 타구의 점 (타구가 없으면 빈 목록)
  List<TrajectoryPoint> get points =>
      flights.isEmpty ? const <TrajectoryPoint>[] : flights.first.points;

  /// 저장 대상 비교: 타구별 궤적, 스타일, 좌우 반전, 부가 요소, 자르기 구간과 자동 여부, 영상 편집 (프리셋 선택 표시는 제외)
  bool hasSameEditAs(ShotContent other) =>
      listEquals(flights, other.flights) &&
      style == other.style &&
      isMirrored == other.isMirrored &&
      overlay == other.overlay &&
      trim == other.trim &&
      isTrimAuto == other.isTrimAuto &&
      clipEdit == other.clipEdit;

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

  /// 타구·스타일·프리셋 선택만 바꾼 내용 (나머지는 그대로, 필드 나열은 여기 한 곳)
  ShotContent copyWith({
    List<BallFlight>? flights,
    TrajectoryStyle? style,
    String? Function()? selectedPresetId,
    ShotOverlay? overlay,
    ShotClipEdit? clipEdit,
  }) => ShotContent(
    flights: flights ?? this.flights,
    style: style ?? this.style,
    selectedPresetId: selectedPresetId != null
        ? selectedPresetId()
        : this.selectedPresetId,
    isMirrored: isMirrored,
    overlay: overlay ?? this.overlay,
    trim: trim,
    isTrimAuto: isTrimAuto,
    isTrimChosenByUser: isTrimChosenByUser,
    clipEdit: clipEdit ?? this.clipEdit,
  );

  /// 구간을 뺀 내용 (비교용)
  ShotContent withoutTrim() => ShotContent(
    flights: flights,
    style: style,
    selectedPresetId: selectedPresetId,
    isMirrored: isMirrored,
    overlay: overlay,
    clipEdit: clipEdit,
  );

  /// 분석 결과에 자동 구간을 적용한 내용 (가위 자동 자르기와 같은 규칙)
  /// 그대로: 이미 구간·자동이 있음, 사용자가 정함, 타격 시각을 모르는 타구가 있음, 만들 구간이 없음
  ShotContent withAutoTrim(Duration videoDuration) {
    if (trim != null ||
        isTrimAuto ||
        isTrimChosenByUser ||
        flights.any((BallFlight flight) => flight.impactTime == null)) {
      return this;
    }
    final ShotTrimRange? suggestion = ShotTrimRange.suggestedForAll(
      flights,
      videoDuration: videoDuration,
    );
    if (suggestion == null) return this;
    return ShotContent(
      flights: flights,
      style: style,
      selectedPresetId: selectedPresetId,
      isMirrored: isMirrored,
      overlay: overlay,
      trim: suggestion,
      isTrimAuto: true,
      clipEdit: clipEdit,
    );
  }

  /// 자동 구간을 지금 타구에 맞춘 내용 (자동 전체·길이를 모르면 그대로)
  /// 직접 정한 구간은 끝이 영상 길이를 넘을 때만 길이에 맞춤
  /// 만들 구간이 없으면 자동인 채 전체, 타구가 없으면 자동 끔
  ShotContent withResolvedTrim(Duration videoDuration) {
    final ShotTrimRange? current = trim;
    if (current == null || videoDuration <= Duration.zero) return this;
    if (!isTrimAuto) {
      if (current.end <= videoDuration) return this;
      // 화면보다 긴 길이로 저장된 끝 (#1133)
      return _withResolvedRange(
        ShotTrimRange.clamped(
          start: current.start,
          end: videoDuration,
          videoDuration: videoDuration,
        ),
        isAuto: false,
      );
    }
    final ShotTrimRange? resolved = ShotTrimRange.resolvedAutoFor(
      current,
      flights,
      videoDuration: videoDuration,
    );
    if (resolved == current) return this;
    return _withResolvedRange(
      resolved,
      isAuto: ShotTrimRange.flightSpansOf(flights).isNotEmpty,
    );
  }

  /// 구간만 바꾼 내용 (null: 전체)
  ShotContent _withResolvedRange(
    ShotTrimRange? range, {
    required bool isAuto,
  }) => ShotContent(
    flights: flights,
    style: style,
    selectedPresetId: selectedPresetId,
    isMirrored: isMirrored,
    overlay: overlay,
    trim: range,
    isTrimAuto: isAuto,
    isTrimChosenByUser: isTrimChosenByUser,
    clipEdit: clipEdit,
  );

  /// presetId: 고른 프리셋, 직접 고친 선이면 null
  ShotContent withStyle(TrajectoryStyle style, String? presetId) =>
      copyWith(style: style, selectedPresetId: () => presetId);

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
    if (isTrimAuto) _isTrimAutoKey: true,
    if (isTrimChosenByUser) _isTrimChosenByUserKey: true,
    if (!clipEdit.isNone) _clipEditKey: clipEdit.toJson(),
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
      isTrimChosenByUser: json[_isTrimChosenByUserKey] == true,
      clipEdit: ShotClipEdit.fromJson(json[_clipEditKey]),
    );
  }
}
