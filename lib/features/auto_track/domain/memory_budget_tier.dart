/// 메모리 예산 등급 3단계 (#223): 낮을수록 메모리를 덜 쓰고 느림, 판정 결과는 모든 등급이 같음
enum MemoryBudgetTier {
  low,
  medium,
  high;

  /// 한 단계 높은 등급 (이미 high 면 high)
  MemoryBudgetTier get higherTier =>
      MemoryBudgetTier.values[index == MemoryBudgetTier.values.length - 1
          ? index
          : index + 1];

  /// 한 단계 낮은 등급 (이미 low 면 low)
  MemoryBudgetTier get lowerTier =>
      MemoryBudgetTier.values[index == 0 ? 0 : index - 1];
}

/// 등급이 바꾸는 값 (속도·메모리만): 판정 관련 값(모델 입력 크기, 탐색 범위, 판정 문턱, 추론 상자 상한)은 여기 두지 않음
/// 결과 불변 근거: 각 값은 "몇 개를 미리·동시에 들고 있나"만 정함, 같은 프레임을 같은 순서로 같은 계산에 넣음
class MemoryBudgetTierSettings {
  const MemoryBudgetTierSettings({
    required this.flightPrefetchChunkCount,
    required this.concurrentFootRegionCount,
    required this.sequentialScaledBatchFrames,
    required this.sequentialSourceBatchFrames,
    required this.sequentialScaledCacheBytes,
    required this.sequentialSourceCacheBytes,
    required this.maximumDecoderSessionCount,
  });

  // 비행 단계에서 추론과 겹쳐 미리 읽어 두는 프레임 묶음 수 (0: 미리 안 읽음, 1: 다음 묶음 1개)
  final int flightPrefetchChunkCount;
  // 발밑 영역을 동시에 읽고 판정하는 구간 수 (구간당 원본 영역 프레임 약 100MB)
  final int concurrentFootRegionCount;
  // 순차 디코더 한 묶음 프레임 수: 분석 크기 회색, 원본 크기 (채널 호출은 응답 바이트 상한으로 더 나눔)
  final int sequentialScaledBatchFrames;
  final int sequentialSourceBatchFrames;
  // 순차 디코더 화소 캐시 상한 (bytes): 분석 크기 회색, 원본 크기
  final int sequentialScaledCacheBytes;
  final int sequentialSourceCacheBytes;
  // 동시에 열어 두는 네이티브 디코더 세션 수 (영상 경로마다 1개)
  final int maximumDecoderSessionCount;

  /// 기록용 값 요약 (현장 피드백·로그)
  Map<String, Object?> toJson() => <String, Object?>{
    'flightPrefetchChunkCount': flightPrefetchChunkCount,
    'concurrentFootRegionCount': concurrentFootRegionCount,
    'sequentialScaledBatchFrames': sequentialScaledBatchFrames,
    'sequentialSourceBatchFrames': sequentialSourceBatchFrames,
    'sequentialScaledCacheBytes': sequentialScaledCacheBytes,
    'sequentialSourceCacheBytes': sequentialSourceCacheBytes,
    'maximumDecoderSessionCount': maximumDecoderSessionCount,
  };
}
