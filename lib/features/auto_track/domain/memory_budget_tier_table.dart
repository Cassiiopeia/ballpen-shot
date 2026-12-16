import 'memory_budget_tier.dart';

/// 메모리 예산 등급표 단일 원본 (#223): 등급별 값, 등급 경계(예산 MB), 예산 > 등급 선택
/// 근거 측정: PC 하네스(앱 Dart AOT + ORT 서버, ORT 6스레드) 튜닝 영상 10편, 등급마다 결과 동일성·메모리 최고치·시간 (이슈 #223 표)
/// ORT 추론 스레드 수는 등급에서 뺌: 2스레드에서 8/10 결과가 1e-10 수준으로 달라짐 (결과 불변 원칙 위반)
abstract final class MemoryBudgetTierTable {
  static const int _megabyte = 1024 * 1024;

  // 저 (메모리 경고 뒤 마지막 단계): 미리읽기 없음, 발밑 구간 1개씩, 디코더 묶음·캐시 절반, 디코더 세션 1개
  // 측정: fast 10/10 동일, 시간 479 > 564초(+18%, 미리읽기 없음), 미리읽기 묶음 1개 = 원본 영역 4장 + 정렬 4장 (수십 MB 추정)
  static const MemoryBudgetTierSettings lowSettings = MemoryBudgetTierSettings(
    flightPrefetchChunkCount: 0,
    concurrentFootRegionCount: 1,
    sequentialScaledBatchFrames: 15,
    sequentialSourceBatchFrames: 6,
    sequentialScaledCacheBytes: 12 * _megabyte,
    sequentialSourceCacheBytes: 8 * _megabyte,
    maximumDecoderSessionCount: 1,
  );

  // 중: 발밑 구간 1개씩(구간당 약 100MB), 디코더 세션 1개 (미리읽기·디코더 묶음·캐시는 고와 같음, 비행 단계 속도 그대로)
  static const MemoryBudgetTierSettings mediumSettings =
      MemoryBudgetTierSettings(
        flightPrefetchChunkCount: 1,
        concurrentFootRegionCount: 1,
        sequentialScaledBatchFrames: 30,
        sequentialSourceBatchFrames: 12,
        sequentialScaledCacheBytes: 24 * _megabyte,
        sequentialSourceCacheBytes: 16 * _megabyte,
        maximumDecoderSessionCount: 1,
      );

  // 고: #205 까지의 고정값 그대로 (실기기 검증된 기본)
  static const MemoryBudgetTierSettings highSettings = MemoryBudgetTierSettings(
    flightPrefetchChunkCount: 1,
    concurrentFootRegionCount: 2,
    sequentialScaledBatchFrames: 30,
    sequentialSourceBatchFrames: 12,
    sequentialScaledCacheBytes: 24 * _megabyte,
    sequentialSourceCacheBytes: 16 * _megabyte,
    maximumDecoderSessionCount: 2,
  );

  // 등급 경계: 분석 시작 시 남은 예산(MB)이 이 값 이상이면 그 등급
  // = 등급별 분석 중 증가 최고치 x 안전 여유 1.5, 증가 최고치 = ORT 최고 약 650MB(하네스 604~674) + 프레임·디코더 몫
  // 고 약 1330MB (프레임·디코더 약 680 추정) > 2000, 중 약 1100MB (발밑 구간 1개·디코더 세션 1개로 약 230MB 덜 씀) > 1650
  static const int highMinimumBudgetMegabytes = 2000;
  static const int mediumMinimumBudgetMegabytes = 1650;

  // 바닥 (#471): 가장 낮은 등급에서도 남은 예산(MB)이 이 값 아래면 분석을 멈추고, 이 값 이상이 되면 이어 감
  // Galaxy 실측(5.5GB): 압박 없는 분석의 최저 628MB, 압박 시 2초에 1081 > 295MB, 76MB 까지 앱 생존
  static const int pauseBelowBudgetMegabytes = 500;
  static const int resumeAtBudgetMegabytes = 800;
  // 등급을 올릴 때 다음 등급 경계에 더하는 여유 비율 (오르내림 반복 방지)
  static const double raiseTierMarginRatio = 1.1;

  /// 등급 > 그 등급으로 시작할 수 있는 최소 예산(MB), 저는 0
  static int minimumBudgetMegabytesOf(MemoryBudgetTier tier) => switch (tier) {
    MemoryBudgetTier.low => 0,
    MemoryBudgetTier.medium => mediumMinimumBudgetMegabytes,
    MemoryBudgetTier.high => highMinimumBudgetMegabytes,
  };

  // 예산을 읽지 못했을 때 등급 (기기 정보 없음: 중간으로 안전하게)
  static const MemoryBudgetTier unknownBudgetTier = MemoryBudgetTier.medium;

  // 예산 관리 없이 돌 때 값 (시험·PC 하네스: 고정값 = 고 등급)
  static const MemoryBudgetTierSettings unmanagedSettings = highSettings;

  /// 등급 > 값
  static MemoryBudgetTierSettings settingsOf(MemoryBudgetTier tier) =>
      switch (tier) {
        MemoryBudgetTier.low => lowSettings,
        MemoryBudgetTier.medium => mediumSettings,
        MemoryBudgetTier.high => highSettings,
      };

  /// 남은 예산(MB) > 등급 (null 이면 unknownBudgetTier)
  static MemoryBudgetTier selectTier(int? budgetMegabytes) {
    if (budgetMegabytes == null) return unknownBudgetTier;
    if (budgetMegabytes >= highMinimumBudgetMegabytes) {
      return MemoryBudgetTier.high;
    }
    if (budgetMegabytes >= mediumMinimumBudgetMegabytes) {
      return MemoryBudgetTier.medium;
    }
    return MemoryBudgetTier.low;
  }
}
