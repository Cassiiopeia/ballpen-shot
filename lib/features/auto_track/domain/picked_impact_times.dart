import 'impact_sound_finder.dart';

/// 사용자가 고른 타격 순간 > 그 앞뒤만 분석할 후보 시각 (#313, 타격음 후보 자리에 넣음)
/// 고른 시각은 "맞기 직전"이라 이탈은 대개 뒤쪽: 후보 2개로 학습 모델 이탈 허용 범위(-0.2~+0.3초)를 고른 시각 -0.1~+0.85초로 넓힘
/// 규칙 방식은 한 타구 간격 안에서 첫 후보만 씀 (이탈 허용 -0.12~+0.22초 > 고른 시각 -0.02~+0.32초)
abstract final class PickedImpactTimes {
  // 고른 시각 기준 후보 시각 (초, 앞 후보가 먼저 쓰임)
  static const List<double> candidateOffsetsSeconds = <double>[0.1, 0.55];
  // 고른 시각 후보의 소리 점수: 사용자 지정이 타격음 확인을 대신함 (판정 D 확정 하한 0.5 이상)
  static const double pickedSoundScore = 1;
  // 고른 시각 기준 타구로 인정하는 임팩트 범위 (초): 후보 창 이탈 허용 범위를 덮음
  static const double acceptedBeforeSeconds = 0.2;
  static const double acceptedAfterSeconds = 1.0;
  // 후보 소리 크기: 타격음 기준 문턱의 배수 (앞 후보가 더 크게 > 규칙 방식 중복 제거에서 앞 후보가 남음)
  static const double _firstPeakRatioMultiple = 2;

  /// 고른 시각(소리 시간축 초) > 후보 타격음 목록
  static List<SoundTransient> toSoundTransients(double pickedSoundSeconds) =>
      <SoundTransient>[
        for (final (int order, double offsetSeconds)
            in candidateOffsetsSeconds.indexed)
          (
            timeSeconds: pickedSoundSeconds + offsetSeconds,
            clickScore: pickedSoundScore,
            peakRatio:
                ImpactSoundFinder.minimumPeakRatio * _firstPeakRatioMultiple -
                order,
            highRatio: 1,
            decayMilliseconds: 0,
          ),
      ];

  /// 임팩트 시각이 고른 시각 앞뒤 인정 범위 안인지 (영상 시간축 초)
  static bool isWithinPickedRange(
    double impactSeconds,
    double pickedVideoSeconds,
  ) =>
      impactSeconds >= pickedVideoSeconds - acceptedBeforeSeconds &&
      impactSeconds <= pickedVideoSeconds + acceptedAfterSeconds;
}
