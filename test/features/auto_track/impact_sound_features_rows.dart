import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/impact_sound_features.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

// 골든: /tmp/ball124/m6_v1/golden_sound.py 가 audio_features.py 로 생성
const String goldenPath =
    'test/features/auto_track/fixtures/impact_sound_golden.json';
// 32kHz 입력 허용 오차: 최대 절대 차이 (정규화 log-mel)
const double maximumExactDifference = 2e-3;
// 48kHz 입력 허용 오차: 평균 절대 차이 (선형 보간 재표본의 고역 감쇠 몫, 실측 평균 0.005·최대 0.036)
const double maximumResampledMeanDifference = 0.15;

/// 확인 행 (학습 모델 경로 표 ball_model_path_test.dart 에서 함께 실행, 시험 수 예산 #109)
TestRows impactSoundFeatureRows() {
  final Map<String, dynamic> golden =
      jsonDecode(File(goldenPath).readAsStringSync()) as Map<String, dynamic>;

  return {
    '32kHz 입력: 클릭 중심·앞쪽 0 채움 경계 모두 일치': () {
      final Float32List modelSignal = ImpactSoundFeatures.toModelSignal(
        synthesizeGoldenSignal(golden, 32000),
      );
      expect(modelSignal.length, golden['modelSignalLength']);
      for (final dynamic entry in golden['goldens'] as List<dynamic>) {
        final ({double maximum, double mean}) difference = compareWithGolden(
          modelSignal,
          entry as Map<String, dynamic>,
        );
        expect(difference.maximum, lessThanOrEqualTo(maximumExactDifference));
      }
    },
    '48kHz 입력: 재표본 후에도 골든과 가까움': () {
      final Float32List modelSignal = ImpactSoundFeatures.toModelSignal(
        synthesizeGoldenSignal(golden, 48000),
      );
      for (final dynamic entry in golden['goldens'] as List<dynamic>) {
        final ({double maximum, double mean}) difference = compareWithGolden(
          modelSignal,
          entry as Map<String, dynamic>,
        );
        expect(
          difference.mean,
          lessThanOrEqualTo(maximumResampledMeanDifference),
        );
      }
    },
  };
}

/// 골든 공식(음 목록 > 클릭) > 지정 표본 속도 오디오
AudioSamples synthesizeGoldenSignal(
  Map<String, dynamic> golden,
  int sampleRate,
) {
  final List<dynamic> tones = golden['tones'] as List<dynamic>;
  final Map<String, dynamic> click = golden['click'] as Map<String, dynamic>;
  final List<dynamic> partials = click['partials'] as List<dynamic>;
  final double clickStartSeconds = (click['startSeconds'] as num).toDouble();
  final double decaySeconds = (click['decaySeconds'] as num).toDouble();
  final double clickAmplitude = (click['amplitude'] as num).toDouble();
  final int sampleCount = ((golden['durationSeconds'] as num) * sampleRate)
      .toInt();
  final Float32List samples = Float32List(sampleCount);
  for (int sample = 0; sample < sampleCount; sample++) {
    final double time = sample / sampleRate;
    double value = 0;
    for (final dynamic tone in tones) {
      final List<dynamic> parts = tone as List<dynamic>;
      value +=
          (parts[1] as num) *
          math.sin(2 * math.pi * (parts[0] as num) * time + (parts[2] as num));
    }
    // 클릭: 시작 이후 지수 감쇠 x 부분음 합
    final double elapsed = time - clickStartSeconds;
    if (elapsed >= 0) {
      double partialSum = 0;
      for (final dynamic partial in partials) {
        final List<dynamic> parts = partial as List<dynamic>;
        partialSum +=
            (parts[1] as num) *
            math.sin(2 * math.pi * (parts[0] as num) * elapsed);
      }
      value += clickAmplitude * math.exp(-elapsed / decaySeconds) * partialSum;
    }
    samples[sample] = value;
  }
  return AudioSamples(samples: samples, sampleRate: sampleRate);
}

/// 골든 1건 <-> Dart log-mel: 최대·평균 절대 차이 (출력에도 기록)
({double maximum, double mean}) compareWithGolden(
  Float32List modelSignal,
  Map<String, dynamic> entry,
) {
  final double centerSeconds = (entry['centerSeconds'] as num).toDouble();
  final List<dynamic> expected = entry['normalizedLogMel'] as List<dynamic>;
  final Float32List actual = ImpactSoundFeatures.logMelAt(
    modelSignal,
    centerSeconds,
  );
  expect(
    actual.length,
    ImpactSoundFeatures.timeFrameCount * ImpactSoundFeatures.melBandCount,
  );
  double maximum = 0;
  double sum = 0;
  for (int index = 0; index < actual.length; index++) {
    final double difference = (actual[index] - (expected[index] as num)).abs();
    maximum = math.max(maximum, difference);
    sum += difference;
  }
  final double mean = sum / actual.length;
  printOnFailure('center $centerSeconds: max $maximum, mean $mean');
  return (maximum: maximum, mean: mean);
}
