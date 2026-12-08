import 'package:flutter/foundation.dart';

/// 스코어 표시 모양 3종: band 띠(얇은 한 줄), card 카드(구석 작은 카드), board 점수판(칸 격자)
enum ScorecardStyle { band, card, board }

/// 스코어 표시 자리 2종: top 위, bottom 아래
enum ScorecardPlacement { top, bottom }

/// 스코어 표시 (샷 단위): 칸 6개(이름, 골프장, 홀, 파, 샷, 타수), 모양, 자리, 보이는 구간
/// 빈 칸은 표시에서 빠지고 6칸이 모두 비면 표시 없음
@immutable
class ShotScorecard {
  const ShotScorecard({
    this.playerName = '',
    this.courseName = '',
    this.hole,
    this.par,
    this.shotNumber,
    this.strokes,
    this.style = ScorecardStyle.band,
    this.placement = ScorecardPlacement.top,
    this.visibleFrom,
    this.visibleUntil,
  });

  /// 표시 없음
  static const ShotScorecard empty = ShotScorecard();

  // 칸 값 범위: 홀 1..18, 파 3·4·5, 샷·타수 1..20, 이름·골프장 글자 수
  static const int maximumHole = 18;
  static const List<int> parChoices = <int>[3, 4, 5];
  static const int maximumShotNumber = 20;
  static const int maximumStrokes = 20;
  static const int maximumPlayerNameLength = 12;
  static const int maximumCourseNameLength = 16;

  // JSON 키
  static const String _playerNameKey = 'playerName';
  static const String _courseNameKey = 'courseName';
  static const String _holeKey = 'hole';
  static const String _parKey = 'par';
  static const String _shotNumberKey = 'shotNumber';
  static const String _strokesKey = 'strokes';
  static const String _styleKey = 'scorecardStyle';
  static const String _placementKey = 'placement';
  static const String _visibleFromKey = 'shownFromMicroseconds';
  static const String _visibleUntilKey = 'shownUntilMicroseconds';

  final String playerName;
  final String courseName;
  final int? hole;
  final int? par;

  /// 이 영상이 그 홀의 몇 번째 샷인지
  final int? shotNumber;

  /// 그 홀의 타수 (파 대비 E·+1·-1은 par와 함께 계산)
  final int? strokes;
  final ScorecardStyle style;
  final ScorecardPlacement placement;

  /// 보이기 시작·끝 (null = 영상 처음·끝)
  final Duration? visibleFrom;
  final Duration? visibleUntil;

  /// 보여 줄 칸이 하나라도 있는지
  bool get hasContent =>
      playerName.isNotEmpty ||
      courseName.isNotEmpty ||
      hole != null ||
      par != null ||
      shotNumber != null ||
      strokes != null;

  /// 보이는 구간을 줄였는지
  bool get hasLimitedRange => visibleFrom != null || visibleUntil != null;

  /// 칸·모양·자리 바꾸기 (숫자 칸은 함수가 null이면 그대로, 함수가 null을 돌려주면 비움)
  ShotScorecard copyWith({
    String? playerName,
    String? courseName,
    int? Function()? hole,
    int? Function()? par,
    int? Function()? shotNumber,
    int? Function()? strokes,
    ScorecardStyle? style,
    ScorecardPlacement? placement,
  }) => ShotScorecard(
    playerName: playerName ?? this.playerName,
    courseName: courseName ?? this.courseName,
    hole: hole != null ? hole() : this.hole,
    par: par != null ? par() : this.par,
    shotNumber: shotNumber != null ? shotNumber() : this.shotNumber,
    strokes: strokes != null ? strokes() : this.strokes,
    style: style ?? this.style,
    placement: placement ?? this.placement,
    visibleFrom: visibleFrom,
    visibleUntil: visibleUntil,
  );

  /// 보이는 구간 바꾸기 (null = 영상 처음·끝)
  ShotScorecard withRange(Duration? from, Duration? until) => ShotScorecard(
    playerName: playerName,
    courseName: courseName,
    hole: hole,
    par: par,
    shotNumber: shotNumber,
    strokes: strokes,
    style: style,
    placement: placement,
    visibleFrom: from,
    visibleUntil: until,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    if (playerName.isNotEmpty) _playerNameKey: playerName,
    if (courseName.isNotEmpty) _courseNameKey: courseName,
    _holeKey: ?hole,
    _parKey: ?par,
    _shotNumberKey: ?shotNumber,
    _strokesKey: ?strokes,
    _styleKey: style.name,
    _placementKey: placement.name,
    _visibleFromKey: ?visibleFrom?.inMicroseconds,
    _visibleUntilKey: ?visibleUntil?.inMicroseconds,
  };

  /// JSON > 스코어 표시 (객체가 아니면 없음, 범위 밖·형이 다른 칸은 비움, 모르는 모양·자리는 첫 값)
  static ShotScorecard fromJson(Object? json) {
    if (json is! Map) return empty;
    final Duration? visibleFrom = _readTime(json[_visibleFromKey]);
    final Duration? visibleUntil = _readTime(json[_visibleUntilKey]);
    // 끝이 시작보다 이르면 영상 전체
    final bool isRangeValid =
        visibleFrom == null ||
        visibleUntil == null ||
        visibleUntil > visibleFrom;
    return ShotScorecard(
      playerName: _readText(json[_playerNameKey], maximumPlayerNameLength),
      courseName: _readText(json[_courseNameKey], maximumCourseNameLength),
      hole: _readNumber(json[_holeKey], maximumHole),
      par: parChoices.contains(json[_parKey]) ? json[_parKey] as int : null,
      shotNumber: _readNumber(json[_shotNumberKey], maximumShotNumber),
      strokes: _readNumber(json[_strokesKey], maximumStrokes),
      style:
          ScorecardStyle.values.asNameMap()[json[_styleKey]] ??
          ScorecardStyle.band,
      placement:
          ScorecardPlacement.values.asNameMap()[json[_placementKey]] ??
          ScorecardPlacement.top,
      visibleFrom: isRangeValid ? visibleFrom : null,
      visibleUntil: isRangeValid ? visibleUntil : null,
    );
  }

  static String _readText(Object? json, int maximumLength) => json is String
      ? String.fromCharCodes(json.trim().runes.take(maximumLength))
      : '';

  static int? _readNumber(Object? json, int maximum) =>
      json is int && json >= 1 && json <= maximum ? json : null;

  static Duration? _readTime(Object? json) =>
      json is int && json > 0 ? Duration(microseconds: json) : null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShotScorecard &&
          other.playerName == playerName &&
          other.courseName == courseName &&
          other.hole == hole &&
          other.par == par &&
          other.shotNumber == shotNumber &&
          other.strokes == strokes &&
          other.style == style &&
          other.placement == placement &&
          other.visibleFrom == visibleFrom &&
          other.visibleUntil == visibleUntil;

  @override
  int get hashCode => Object.hash(
    playerName,
    courseName,
    hole,
    par,
    shotNumber,
    strokes,
    style,
    placement,
    visibleFrom,
    visibleUntil,
  );
}
