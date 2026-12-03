import 'dart:math' as math;
import 'dart:typed_data';

/// 오디오 표본: 모노 -1..1과 표본 속도(Hz)
class AudioSamples {
  const AudioSamples({required this.samples, required this.sampleRate});

  final Float32List samples;
  final int sampleRate;
}

/// 짧은 소리 후보: 시작 시각과 타구음다운 정도(0..1)
typedef SoundTransient = ({
  double timeSeconds,
  double clickScore,
  double peakRatio,
  double highRatio,
  double decayMilliseconds,
});

/// 타구음 찾기: 2ms 단위 고주파 에너지가 직전 배경보다 훨씬 큰 봉우리
/// 타구음 점수: 고주파 비율이 높고 배경보다 훨씬 클수록 1에 가까움 (둔탁한 디봇 소리는 낮음)
/// 울림이 긴 실내 연습장 타구음(소멸 50~60ms)도 통과하도록 소멸 시간은 아주 긴 소리만 깎음
abstract final class ImpactSoundFinder {
  // 분석 표본 속도 상한 (Hz): 넘으면 두 표본씩 평균해 절반으로
  static const int maximumAnalysisSampleRate = 32000;
  // 에너지 묶음 길이 (초)
  static const double hopSeconds = 0.002;
  // 배경 추정 구간: 직전 묶음 수 (200ms)와 봉우리 직전 제외 묶음 수
  static const int backgroundHopCount = 100;
  static const int backgroundGapHopCount = 2;
  // 봉우리 판정: 앞뒤 묶음 수 (50ms), 배경 대비 에너지 배수
  static const int peakNeighborHopCount = 25;
  static const double minimumPeakRatio = 40;
  // 시작점 탐색: 거슬러 올라갈 묶음 수와 봉우리 대비 에너지 비율
  static const int onsetSearchHopCount = 5;
  static const double onsetEnergyRatio = 0.25;
  // 소멸 측정: 최대 묶음 수 (150ms)와 봉우리 대비 에너지 비율
  static const int maximumDecayHopCount = 75;
  static const double decayEnergyRatio = 0.1;
  // 점수 환산: 고주파 비율 시작값·폭, 소멸 시간 상한·폭 (ms)
  static const double highRatioFloor = 0.15;
  static const double highRatioSpan = 0.6;
  static const double decayCeilingMilliseconds = 150;
  static const double decaySpanMilliseconds = 60;
  // 점수 환산: 배경 대비 에너지 배수의 시작값, 그 10배에서 만점
  static const double loudnessFloorRatio = 40;

  static List<SoundTransient> find(AudioSamples audio) =>
      findAbove(audio, minimumPeakRatio);

  /// 배경 대비 에너지 배수 하한을 지정한 타구음 후보
  static List<SoundTransient> findAbove(
    AudioSamples audio,
    double lowestPeakRatio,
  ) {
    final AudioSamples analysisAudio = _reduceSampleRate(audio);
    final Float32List samples = analysisAudio.samples;
    final int hopSamples = (analysisAudio.sampleRate * hopSeconds).round();
    final int hopCount = samples.length ~/ hopSamples;
    final (:totalEnergy, :highEnergy) = _measureEnergy(
      samples,
      hopSamples,
      hopCount,
    );
    final List<SoundTransient> transients = <SoundTransient>[];
    for (
      int hop = backgroundHopCount;
      hop < hopCount - maximumDecayHopCount;
      hop++
    ) {
      if (!_isPeak(highEnergy, hop)) continue;
      final double background =
          _median(
            highEnergy,
            hop - backgroundHopCount,
            hop - backgroundGapHopCount,
          ) +
          1e-9;
      if (highEnergy[hop] < lowestPeakRatio * background) continue;
      int onsetHop = hop;
      while (onsetHop > hop - onsetSearchHopCount &&
          highEnergy[onsetHop - 1] > onsetEnergyRatio * highEnergy[hop]) {
        onsetHop--;
      }
      final double peakEnergy = math.max(
        totalEnergy[hop - 1],
        math.max(totalEnergy[hop], totalEnergy[hop + 1]),
      );
      int decayHops = maximumDecayHopCount;
      for (int offset = 1; offset < maximumDecayHopCount; offset++) {
        if (totalEnergy[hop + offset] < decayEnergyRatio * peakEnergy) {
          decayHops = offset;
          break;
        }
      }
      final double highRatio = highEnergy[hop] / (totalEnergy[hop] + 1e-9);
      final double actualHopSeconds = hopSamples / analysisAudio.sampleRate;
      final double decayMilliseconds = decayHops * actualHopSeconds * 1000;
      final double peakRatio = highEnergy[hop] / background;
      final double loudnessScore =
          (math.log(peakRatio / loudnessFloorRatio) / math.ln10).clamp(
            0.0,
            1.0,
          );
      final double clickScore =
          ((highRatio - highRatioFloor) / highRatioSpan).clamp(0.0, 1.0) *
          loudnessScore *
          ((decayCeilingMilliseconds - decayMilliseconds) /
                  decaySpanMilliseconds)
              .clamp(0.0, 1.0);
      transients.add((
        timeSeconds: onsetHop * actualHopSeconds,
        clickScore: clickScore,
        peakRatio: peakRatio,
        highRatio: highRatio,
        decayMilliseconds: decayMilliseconds,
      ));
    }
    return transients;
  }

  /// 묶음별 전체 에너지와 고주파 에너지
  static ({Float64List totalEnergy, Float64List highEnergy}) _measureEnergy(
    Float32List samples,
    int hopSamples,
    int hopCount,
  ) {
    final Float64List totalEnergy = Float64List(hopCount);
    final Float64List highEnergy = Float64List(hopCount);
    double previousSample = 0;
    for (int hop = 0; hop < hopCount; hop++) {
      double total = 0;
      double high = 0;
      for (int offset = 0; offset < hopSamples; offset++) {
        final double sample = samples[hop * hopSamples + offset];
        // 1차 차분: 고주파 강조
        final double difference = sample - previousSample;
        previousSample = sample;
        total += sample * sample;
        high += difference * difference;
      }
      totalEnergy[hop] = total;
      highEnergy[hop] = high;
    }
    return (totalEnergy: totalEnergy, highEnergy: highEnergy);
  }

  static AudioSamples _reduceSampleRate(AudioSamples audio) {
    if (audio.sampleRate <= maximumAnalysisSampleRate) return audio;
    final Float32List halved = Float32List(audio.samples.length ~/ 2);
    for (int sampleIndex = 0; sampleIndex < halved.length; sampleIndex++) {
      halved[sampleIndex] =
          (audio.samples[2 * sampleIndex] +
              audio.samples[2 * sampleIndex + 1]) /
          2;
    }
    return AudioSamples(samples: halved, sampleRate: audio.sampleRate ~/ 2);
  }

  static bool _isPeak(Float64List energy, int hop) {
    final int end = math.min(hop + peakNeighborHopCount + 1, energy.length);
    for (
      int neighbor = hop - peakNeighborHopCount;
      neighbor < end;
      neighbor++
    ) {
      if (energy[neighbor] > energy[hop]) return false;
    }
    return true;
  }

  static double _median(Float64List values, int startIndex, int endIndex) {
    final Float64List sorted = values.sublist(startIndex, endIndex)..sort();
    final int middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }
}
