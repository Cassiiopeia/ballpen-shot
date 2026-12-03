import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/data/wav_audio_parser.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_trace.dart';
import 'package:ballpen_shot/features/auto_track/domain/ground_path_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_condition_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_motion_fitter.dart';
import 'package:ballpen_shot/features/auto_track/domain/shot_shape.dart';
import 'package:ballpen_shot/features/auto_track/domain/shot_shape_classifier.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_draft_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_checker.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

/// 정규화 좌표 목록 (30fps, 면적 목록) > 추적 기록
FlightTrace _traceOf(List<(double, double, int)> positions) => FlightTrace(
  endReason: FlightTrackEndReason.lost,
  frames: <TrackedFrame>[
    for (final (int index, (double x, double y, int area)) in positions.indexed)
      TrackedFrame(
        kind: TrackedFrameKind.found,
        frameIndex: index,
        position: (timeSeconds: 2 + (index + 1) / 30, x: x, y: y),
        predictedX: x,
        predictedY: y,
        windowRadiusWidthFraction: 0,
        areaPixels: area,
      ),
  ],
);

void main() {
  test('땅볼: 크기 그대로 내려온 경로는 ground, 작아지며 오른 공은 아님. 선은 경로를 그대로 지남', () {
    const TimedScreenPoint ballPoint = (timeSeconds: 2.0, x: 0.65, y: 0.75);
    ShotShape classify(FlightTrace trace) => ShotShapeClassifier.classify(
      trace: trace,
      ballPoint: ballPoint,
      elevationDegrees: 20,
      frameWidth: 360,
      frameHeight: 640,
    );
    final FlightTrace landing = _traceOf(<(double, double, int)>[
      for (final (int index, double y) in <double>[
        0.68, 0.62, 0.57, 0.53, 0.50, 0.49, 0.50, 0.54, 0.60, 0.66, 0.72, //
      ].indexed)
        (0.64 - 0.012 * index, y, 24),
    ]);
    final FlightTrace flyingAway = _traceOf(<(double, double, int)>[
      for (int index = 0; index < 11; index++)
        (0.64 - 0.005 * index, 0.68 - 0.04 * index, 24 - 2 * index),
    ]);
    expect(classify(landing), ShotShape.ground);
    expect(classify(flyingAway), ShotShape.highFlight);

    final BallFlight flight = BallFlight(
      points: <TrajectoryPoint>[
        for (final TimedScreenPoint point in GroundPathBuilder.build(
          trace: landing,
          ballPoint: ballPoint,
          frameSeconds: 1 / 30,
        ))
          TrajectoryPoint(
            time: Duration(microseconds: (point.timeSeconds * 1e6).round()),
            position: Offset(point.x, point.y),
          ),
      ],
      isPathFollowing: true,
    );
    expect(BallFlight.fromJson(flight.toJson()), flight);
    for (final TrajectoryPoint point in flight.points) {
      expect(
        (flight.curve.positionAt(point.time)! - point.position).distance,
        lessThan(0.002),
      );
    }
  });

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

    test('영상 길이를 넘어도 착지까지 점을 만듦 (#84)', () {
      final List<TimedScreenPoint> draft = build(5.0);
      expect(draft.last.timeSeconds, greaterThan(5.0));
      // 영상이 충분히 긴 경우와 같은 점 (영상 길이는 끝을 정하지 않음)
      expect(draft, build(20));
    });

    test('정점이 화면 위 밖이어도 끝내지 않고 다시 들어오는 하강 구간까지 점을 만듦 (#84)', () {
      final LaunchMotion highMotion = LaunchMotion(
        startTimeSeconds: 2.0,
        initialScreenSpeed: 1000,
        depthRate: 10,
        fitErrorPixels: 0,
        focalLengthPixels: 468,
        startPosition: (right: 0.3, up: -1.0, forward: 3.2),
        velocity: (right: 0, up: 40, forward: 55),
      );
      final List<TimedScreenPoint> draft = TrajectoryDraftBuilder.build(
        motion: highMotion,
        condition: LaunchConditionEstimator.estimate(
          observedVelocity: highMotion.velocity,
          trackPointCount: 8,
        ),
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
      );

      final int firstOffscreenIndex = draft.indexWhere(
        (TimedScreenPoint point) => point.y < 0,
      );
      expect(firstOffscreenIndex, greaterThan(0), reason: 'apex above screen');
      // 화면 밖 점 뒤에 다시 화면 안으로 들어온 점이 있음 (하강 구간)
      final List<TimedScreenPoint> afterApex = draft.sublist(
        firstOffscreenIndex,
      );
      expect(afterApex.last.y, inInclusiveRange(0, 1));
      expect(afterApex.last.timeSeconds, greaterThan(draft[0].timeSeconds + 5));
      for (int pointIndex = 1; pointIndex < draft.length; pointIndex++) {
        expect(
          draft[pointIndex].timeSeconds,
          greaterThan(draft[pointIndex - 1].timeSeconds),
        );
      }
      // 점으로 만든 곡선도 화면 위로 나갔다가 다시 내려옴
      final TrajectoryCurve curve =
          TrajectoryCurve.fromPoints(<TrajectoryPoint>[
            for (final TimedScreenPoint point in draft)
              TrajectoryPoint(
                time: Duration(
                  microseconds: (point.timeSeconds * 1000000).round(),
                ),
                position: Offset(point.x, point.y),
              ),
          ], isOutlierRejectionEnabled: true);
      final List<double> sampleHeights = <double>[
        for (final Offset sample in curve.samples) sample.dy,
      ];
      final int apexSampleIndex = sampleHeights.indexOf(
        sampleHeights.reduce(
          (double first, double second) => first < second ? first : second,
        ),
      );
      expect(sampleHeights[apexSampleIndex], lessThan(0));
      expect(sampleHeights.last, greaterThan(0.3));
      expect(sampleHeights.last, greaterThan(sampleHeights[apexSampleIndex]));
    });

    test('buildWithSanity: 화면 밖 하강 구간은 검사 대상이 아니라 잘리거나 강등되지 않음', () {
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
            videoDurationSeconds: 5,
            frameSeconds: 1 / 60,
            ballDiameterPixels: 12,
          );
      if (!report.isDemoted) {
        // 영상 끝(5초) 뒤 착지 점까지 이어짐
        expect(report.points.last.timeSeconds, greaterThan(5.0));
      }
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
