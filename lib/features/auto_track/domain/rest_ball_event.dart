/// 정지 공 자취: 위치(히트맵 px, 정지 구간 중앙값), 순번 3개(히트맵 목록 기준), 전체 평균 값
class RestTrack {
  const RestTrack({
    required this.x,
    required this.y,
    required this.startIndex,
    required this.restEndIndex,
    required this.endIndex,
    required this.meanValue,
  });

  final double x;
  final double y;
  // 정지 구간 시작 순번
  final int startIndex;
  // 정지 구간 마지막 순번
  final int restEndIndex;
  // 자취 마지막 순번
  final int endIndex;
  final double meanValue;
}

/// 정지 공 이탈 사건: 이탈 프레임, 위치(기준 좌표 px), 정지 시작 프레임, 점수(자취 평균 값)
class RestBallEvent {
  const RestBallEvent({
    required this.departureFrame,
    required this.x,
    required this.y,
    required this.restStartFrame,
    required this.score,
  });

  final int departureFrame;
  final double x;
  final double y;
  final int restStartFrame;
  final double score;
}
