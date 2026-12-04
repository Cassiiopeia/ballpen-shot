import 'dart:math' as math;
import 'dart:typed_data';

import 'impact_sound_finder.dart';

/// 타구음 모델 입력 전처리: 16kHz 신호 변환, 후보 시각 log-mel [64 x 40]
/// 참조 구현 audio_features.py 와 같은 수식 (32kHz 선형 보간 재표본만 추가)
abstract final class ImpactSoundFeatures {
  static const int timeFrameCount = 64;
  static const int melBandCount = 40;

  // 표본 속도 (Hz): 저역통과 입력 32kHz, 모델 입력 16kHz
  static const int sourceSampleRate = 32000;
  static const int modelSampleRate = 16000;
  // 저역통과 FIR: 탭 수, 차단 주파수 (Hz)
  static const int lowpassTapCount = 63;
  static const double lowpassCutoffHertz = 7600;
  // 프레임: 창 400 표본 (25ms), 이동 160 표본 (10ms), 푸리에 512점
  static const int windowSampleCount = 400;
  static const int hopSampleCount = 160;
  static const int fourierSize = 512;
  static const int spectrumBinCount = fourierSize ~/ 2 + 1;
  // 구간 길이: (64 - 1) x 160 + 400 = 10480 표본
  static const int segmentSampleCount =
      (timeFrameCount - 1) * hopSampleCount + windowSampleCount;
  // mel 범위 (Hz), log 안정 상수
  static const double melLowHertz = 50;
  static const double melHighHertz = 8000;
  static const double logFloor = 1e-6;
  // 고정 정규화: (L - (-4)) / 5
  static const double normalizationMean = -4;
  static const double normalizationScale = 5;

  static final Float64List _lowpassKernel = _buildLowpassKernel();
  static final Float64List _hannWindow = _buildHannWindow();
  static final Float64List _cosineTable = _buildTrigonometricTable(math.cos);
  static final Float64List _sineTable = _buildTrigonometricTable(math.sin);
  static final Int32List _bitReversedIndices = _buildBitReversedIndices();
  static final List<_MelBand> _melBands = _buildMelBands();

  /// 앱 오디오 > 모델 입력용 16kHz 신호 (32kHz 재표본 > 저역통과 > 짝수 표본)
  static Float32List toModelSignal(AudioSamples audio) =>
      _lowpassEvenSamples(_resampleToSourceRate(audio));

  /// 16kHz 신호, 후보 시각(초) > 정규화 log-mel [64 x 40] 행 우선 (시간, mel)
  static Float32List logMelAt(Float32List modelSignal, double centerSeconds) {
    final Float32List segment = _cutSegment(modelSignal, centerSeconds);
    final Float32List features = Float32List(timeFrameCount * melBandCount);
    final Float64List real = Float64List(fourierSize);
    final Float64List imaginary = Float64List(fourierSize);
    final Float64List power = Float64List(spectrumBinCount);
    for (int frame = 0; frame < timeFrameCount; frame++) {
      // 창 적용 > 뒤 0 채움 > 파워 스펙트럼
      final int frameStart = frame * hopSampleCount;
      real.fillRange(0, fourierSize, 0);
      imaginary.fillRange(0, fourierSize, 0);
      for (int index = 0; index < windowSampleCount; index++) {
        real[index] = segment[frameStart + index] * _hannWindow[index];
      }
      _transformInPlace(real, imaginary);
      for (int bin = 0; bin < spectrumBinCount; bin++) {
        power[bin] = real[bin] * real[bin] + imaginary[bin] * imaginary[bin];
      }
      // mel 합 > ln > 고정 정규화
      for (int band = 0; band < melBandCount; band++) {
        final _MelBand melBand = _melBands[band];
        double energy = 0;
        for (int offset = 0; offset < melBand.weights.length; offset++) {
          energy += power[melBand.firstBin + offset] * melBand.weights[offset];
        }
        features[frame * melBandCount + band] =
            (math.log(energy + logFloor) - normalizationMean) /
            normalizationScale;
      }
    }
    return features;
  }

  /// 임의 표본 속도 > 32kHz (선형 보간 y(n/32000초), 32kHz 면 그대로)
  static Float32List _resampleToSourceRate(AudioSamples audio) {
    final Float32List input = audio.samples;
    if (audio.sampleRate == sourceSampleRate || input.isEmpty) return input;
    final double sourceStep = audio.sampleRate / sourceSampleRate;
    final int outputLength =
        (input.length * sourceSampleRate / audio.sampleRate).floor();
    final int lastIndex = input.length - 1;
    final Float32List output = Float32List(outputLength);
    for (int sample = 0; sample < outputLength; sample++) {
      final double position = sample * sourceStep;
      final int index = math.min(position.floor(), lastIndex);
      final int nextIndex = math.min(index + 1, lastIndex);
      final double fraction = position - index;
      output[sample] =
          input[index] + (input[nextIndex] - input[index]) * fraction;
    }
    return output;
  }

  /// 32kHz > 저역통과(지연 31 보정, 범위 밖 0) > 짝수 표본 16kHz
  static Float32List _lowpassEvenSamples(Float32List input) {
    const int delay = (lowpassTapCount - 1) ~/ 2;
    final int inputLength = input.length;
    final Float32List output = Float32List((inputLength + 1) ~/ 2);
    for (int sample = 0; sample < output.length; sample++) {
      // y[n] = Σ h[k]·x[n+31-k], n = 2·sample
      final int shiftedCenter = 2 * sample + delay;
      final int firstTap = math.max(0, shiftedCenter - (inputLength - 1));
      final int lastTap = math.min(lowpassTapCount - 1, shiftedCenter);
      double filtered = 0;
      for (int tap = firstTap; tap <= lastTap; tap++) {
        filtered += _lowpassKernel[tap] * input[shiftedCenter - tap];
      }
      output[sample] = filtered;
    }
    return output;
  }

  /// 후보 시각 중심 10480 표본 (시작 = 중심 - 5120 - 120), 신호 밖 0
  static Float32List _cutSegment(Float32List signal, double centerSeconds) {
    final int center = _roundHalfToEven(centerSeconds * modelSampleRate);
    final int start =
        center -
        timeFrameCount * hopSampleCount ~/ 2 -
        (windowSampleCount - hopSampleCount) ~/ 2;
    final Float32List segment = Float32List(segmentSampleCount);
    final int first = math.max(0, start);
    final int last = math.min(signal.length, start + segmentSampleCount);
    if (last > first) {
      segment.setRange(first - start, last - start, signal, first);
    }
    return segment;
  }

  /// 반올림 (0.5 는 짝수 쪽, Python round 와 동일)
  static int _roundHalfToEven(double number) {
    final double lower = number.floorToDouble();
    final double fraction = number - lower;
    final int lowerInteger = lower.toInt();
    if (fraction > 0.5) return lowerInteger + 1;
    if (fraction < 0.5) return lowerInteger;
    return lowerInteger.isEven ? lowerInteger : lowerInteger + 1;
  }

  /// 512점 복소 푸리에 변환 (기수 2, 제자리, 정방향 e^{-i2πkn/N})
  static void _transformInPlace(Float64List real, Float64List imaginary) {
    // 비트 역순 재배치
    for (int index = 0; index < fourierSize; index++) {
      final int swapIndex = _bitReversedIndices[index];
      if (swapIndex > index) {
        final double realValue = real[index];
        real[index] = real[swapIndex];
        real[swapIndex] = realValue;
        final double imaginaryValue = imaginary[index];
        imaginary[index] = imaginary[swapIndex];
        imaginary[swapIndex] = imaginaryValue;
      }
    }
    // 나비 연산 단계 (길이 2 > 4 > ... > 512)
    for (int size = 2; size <= fourierSize; size *= 2) {
      final int half = size ~/ 2;
      final int tableStep = fourierSize ~/ size;
      for (int blockStart = 0; blockStart < fourierSize; blockStart += size) {
        for (int offset = 0; offset < half; offset++) {
          final double twiddleReal = _cosineTable[offset * tableStep];
          final double twiddleImaginary = -_sineTable[offset * tableStep];
          final int upper = blockStart + offset;
          final int lower = upper + half;
          final double productReal =
              twiddleReal * real[lower] - twiddleImaginary * imaginary[lower];
          final double productImaginary =
              twiddleReal * imaginary[lower] + twiddleImaginary * real[lower];
          real[lower] = real[upper] - productReal;
          imaginary[lower] = imaginary[upper] - productImaginary;
          real[upper] += productReal;
          imaginary[upper] += productImaginary;
        }
      }
    }
  }

  /// h[n] = 2fc·sinc(2fc(n-31))·hamming(n), 합 1 정규화 (fc = 7600/32000)
  static Float64List _buildLowpassKernel() {
    const double normalizedCutoff = lowpassCutoffHertz / sourceSampleRate;
    const double middle = (lowpassTapCount - 1) / 2;
    final Float64List kernel = Float64List(lowpassTapCount);
    double sum = 0;
    for (int tap = 0; tap < lowpassTapCount; tap++) {
      final double argument = 2 * normalizedCutoff * (tap - middle);
      final double sinc = argument == 0
          ? 1
          : math.sin(math.pi * argument) / (math.pi * argument);
      final double hamming =
          0.54 - 0.46 * math.cos(2 * math.pi * tap / (lowpassTapCount - 1));
      kernel[tap] = 2 * normalizedCutoff * sinc * hamming;
      sum += kernel[tap];
    }
    for (int tap = 0; tap < lowpassTapCount; tap++) {
      kernel[tap] /= sum;
    }
    return kernel;
  }

  /// 주기형 Hann: w[n] = 0.5 - 0.5·cos(2πn/400)
  static Float64List _buildHannWindow() => Float64List.fromList([
    for (int index = 0; index < windowSampleCount; index++)
      0.5 - 0.5 * math.cos(2 * math.pi * index / windowSampleCount),
  ]);

  /// 회전 인자 표: f(2πk/512), k = 0..255
  static Float64List _buildTrigonometricTable(
    double Function(num) trigonometric,
  ) => Float64List.fromList([
    for (int index = 0; index < fourierSize ~/ 2; index++)
      trigonometric(2 * math.pi * index / fourierSize),
  ]);

  /// 9비트 역순 색인 (512 = 2^9)
  static Int32List _buildBitReversedIndices() {
    final int bitCount = (math.log(fourierSize) / math.ln2).round();
    final Int32List indices = Int32List(fourierSize);
    for (int index = 0; index < fourierSize; index++) {
      int reversed = 0;
      for (int bit = 0; bit < bitCount; bit++) {
        reversed = (reversed << 1) | ((index >> bit) & 1);
      }
      indices[index] = reversed;
    }
    return indices;
  }

  /// HTK mel 삼각 필터 40개 (꼭대기 1, 면적 정규화 없음, 0 아닌 구간만 보관)
  static List<_MelBand> _buildMelBands() {
    double hertzToMel(double hertz) =>
        2595 * math.log(1 + hertz / 700) / math.ln10;
    double melToHertz(double mel) => 700 * (math.pow(10, mel / 2595) - 1);
    // 50~8000Hz 를 mel 균등 42점 > Hz 경계
    final double lowMel = hertzToMel(melLowHertz);
    final double highMel = hertzToMel(melHighHertz);
    final List<double> edges = [
      for (int index = 0; index < melBandCount + 2; index++)
        melToHertz(lowMel + (highMel - lowMel) * index / (melBandCount + 1)),
    ];
    const double binHertz = modelSampleRate / fourierSize;
    return [
      for (int band = 0; band < melBandCount; band++)
        _MelBand.fromTriangle(
          low: edges[band],
          center: edges[band + 1],
          high: edges[band + 2],
          binHertz: binHertz,
        ),
    ];
  }
}

/// mel 필터 1개: 0 아닌 첫 주파수 칸과 이어지는 가중치
class _MelBand {
  const _MelBand(this.firstBin, this.weights);

  /// 삼각형 경계(Hz) > 칸별 max(0, min(상승, 하강)) 중 0 아닌 구간
  factory _MelBand.fromTriangle({
    required double low,
    required double center,
    required double high,
    required double binHertz,
  }) {
    final List<double> allWeights = [
      for (int bin = 0; bin < ImpactSoundFeatures.spectrumBinCount; bin++)
        math.max(
          0,
          math.min(
            (bin * binHertz - low) / (center - low),
            (high - bin * binHertz) / (high - center),
          ),
        ),
    ];
    final int firstBin = allWeights.indexWhere((weight) => weight > 0);
    final int lastBin = allWeights.lastIndexWhere((weight) => weight > 0);
    if (firstBin < 0) return _MelBand(0, Float64List(0));
    return _MelBand(
      firstBin,
      Float64List.fromList(allWeights.sublist(firstBin, lastBin + 1)),
    );
  }

  final int firstBin;
  final Float64List weights;
}
