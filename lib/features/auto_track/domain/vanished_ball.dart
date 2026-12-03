/// 사라진 것이 확인된 정지 공 (원본 해상도 px, 기준 프레임 좌표)
class VanishedBall {
  const VanishedBall({
    required this.x,
    required this.y,
    required this.diameter,
    required this.contrast,
    required this.departureFrame,
    required this.referenceFrame,
    required this.groundCorrelation,
    required this.score,
  });

  final double x;
  final double y;
  final int diameter;
  final double contrast;
  // 공이 처음 안 보인 영상 프레임 번호
  final int departureFrame;
  // 좌표의 기준이 되는 영상 프레임 번호
  final int referenceFrame;
  final double groundCorrelation;
  final double score;

  /// 로그 한 줄: 이탈 프레임, 위치·지름(원본 px), 둘레 대비, 지면 상관, 점수
  String describe() =>
      'departure=$departureFrame x=${x.round()} y=${y.round()} d=$diameter'
      ' contrast=${contrast.round()}'
      ' ground=${groundCorrelation.toStringAsFixed(2)}'
      ' score=${score.toStringAsFixed(3)}';
}
