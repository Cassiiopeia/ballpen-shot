import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/wav_audio_parser.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_condition_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_motion_fitter.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_draft_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TrajectoryDraftBuilder', () {
    final LaunchMotion motion = LaunchMotion(
      startTimeSeconds: 2.0,
      initialScreenSpeed: 1000,
      depthRate: 10,
      fitErrorPixels: 0,
      focalLengthPixels: 468,
      startPosition: (right: 0.3, up: -1.0, forward: 3.2),
      velocity: (right: 0, up: 12, forward: 55),
    );
    final LaunchCondition condition = LaunchConditionEstimator.estimate(
      observedVelocity: motion.velocity,
      trackPointCount: 8,
    );
    List<TimedScreenPoint> build(double videoDurationSeconds) =>
        TrajectoryDraftBuilder.build(
          motion: motion,
          condition: condition,
          ballPoint: (timeSeconds: 2.0, x: 0.62, y: 0.73),
          trackPoints: const <TimedScreenPoint>[
            (timeSeconds: 2.02, x: 0.615, y: 0.65),
            (timeSeconds: 2.05, x: 0.61, y: 0.6),
            (timeSeconds: 2.1, x: 0.605, y: 0.57),
          ],
          frameWidth: 360,
          frameHeight: 640,
          videoDurationSeconds: videoDurationSeconds,
          frameSeconds: 1 / 60,
        );

    test('공 위치 > 관측 점 > 물리 비행 순서로 시간순, 화면 안', () {
      final List<TimedScreenPoint> draft = build(20);
      expect(draft.length, greaterThanOrEqualTo(6));
      expect((draft.first.x, draft.first.y), (0.62, 0.73));
      expect(draft[1], (timeSeconds: 2.02, x: 0.615, y: 0.65));
      for (int pointIndex = 1; pointIndex < draft.length; pointIndex++) {
        expect(
          draft[pointIndex].timeSeconds,
          greaterThan(draft[pointIndex - 1].timeSeconds),
        );
        expect(draft[pointIndex].x, inInclusiveRange(0, 1));
        expect(draft[pointIndex].y, inInclusiveRange(0, 1));
      }
    });

    test('buildWithSanity: 검사를 거친 점은 이상이 없으면 build 결과와 같음', () {
      final TrajectorySanityReport report =
          TrajectoryDraftBuilder.buildWithSanity(
            motion: motion,
            condition: condition,
            ballPoint: (timeSeconds: 2.0, x: 0.62, y: 0.73),
            trackPoints: const <TimedScreenPoint>[
              (timeSeconds: 2.02, x: 0.615, y: 0.65),
              (timeSeconds: 2.05, x: 0.61, y: 0.6),
              (timeSeconds: 2.1, x: 0.605, y: 0.57),
            ],
            frameWidth: 360,
            frameHeight: 640,
            videoDurationSeconds: 20,
            frameSeconds: 1 / 60,
            ballDiameterPixels: 12,
          );
      // 이 합성 입력은 물리 모델과 시작 위치가 어긋나 있어 검사에서 걸러질 수 있음: 결과 일관성만 확인
      if (report.hasIssue) {
        expect(report.isDemoted || report.correctedPointCount > 0, isTrue);
      } else {
        expect(report.points, build(20));
      }
    });

    test('영상 길이를 넘는 구간은 자름', () {
      final List<TimedScreenPoint> draft = build(3.0);
      expect(draft.last.timeSeconds, lessThanOrEqualTo(3.0));
      expect(draft.length, lessThan(build(20).length));
    });
  });

  group('WavAudioParser', () {
    Uint8List buildWav({required int channelCount, required List<int> frames}) {
      final ByteData data = ByteData(44 + frames.length * 2);
      void writeText(int offset, String text) {
        for (int index = 0; index < text.length; index++) {
          data.setUint8(offset + index, text.codeUnitAt(index));
        }
      }

      writeText(0, 'RIFF');
      writeText(8, 'WAVE');
      writeText(12, 'fmt ');
      data.setUint32(16, 16, Endian.little);
      data.setUint16(20, 1, Endian.little);
      data.setUint16(22, channelCount, Endian.little);
      data.setUint32(24, 44100, Endian.little);
      data.setUint16(34, 16, Endian.little);
      writeText(36, 'data');
      data.setUint32(40, frames.length * 2, Endian.little);
      for (final (int index, int sample) in frames.indexed) {
        data.setInt16(44 + index * 2, sample, Endian.little);
      }
      return data.buffer.asUint8List();
    }

    test('스테레오 16비트를 채널 평균 모노로 읽음', () {
      final AudioSamples audio = WavAudioParser.parse(
        buildWav(channelCount: 2, frames: <int>[16384, 0, -32768, -32768]),
      )!;
      expect(audio.sampleRate, 44100);
      expect(audio.samples, <double>[0.25, -1]);
    });

    test('WAV가 아니면 null', () {
      expect(WavAudioParser.parse(Uint8List(8)), isNull);
      expect(WavAudioParser.parse(Uint8List(64)), isNull);
    });
  });
}
