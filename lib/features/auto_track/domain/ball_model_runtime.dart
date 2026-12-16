import 'dart:typed_data';

/// 공 히트맵 모델 종류: address 정지 공·이탈(1/2 축소 띠), flight 비행 공(원본 해상도)
enum BallHeatmapModelKind { address, flight }

/// 학습 모델 실행 계약 (#148): 공 히트맵 2종 + 타구음 점수
/// 입력 frames = [9, height, width] 행 우선 (RGB x 앞·현재·뒤 프레임, 0..1), height·width는 8의 배수
abstract class BallModelRuntime {
  /// 분석 로그용 추론 스레드 설정 (예: ortIntraOpThreads=default processors=8)
  String get threadSettingLabel;

  /// 히트맵 추론 실행 장치 이름 (판단값 inference 줄, 예: CPU, CoreML)
  String get acceleratorLabel;

  /// 3프레임 묶음 > 가운데 프레임 공 히트맵 확률 [height x width] (시드 3개 평균)
  Future<Float32List> predictHeatmap(
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  });

  /// 정규화 log-mel [64 x 40] > 내 타격 확률 (시드 3개 평균)
  Future<double> scoreImpactSound(Float32List logMel);

  /// 분석 1건 동안 히트맵 모델 자원 유지 > 끝나면 쓰는 분석이 없을 때 반환 (#205, 큐 연속 분석에 메모리가 쌓이지 않게)
  Future<T> useHeatmapSessions<T>(Future<T> Function() analysis);

  /// 추론 중이 아니면 모델 세션 닫기 (다음 추론이 다시 만듦)
  Future<void> releaseIdleSessions();
}
