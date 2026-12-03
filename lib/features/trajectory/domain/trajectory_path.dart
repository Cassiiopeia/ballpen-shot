import 'dart:ui';

/// 궤적 모양: 매개변수 > 화면 비율 위치 (2차 곡선 또는 점을 따라가는 경로)
abstract interface class TrajectoryPath {
  Offset positionAt(double parameter);
}
