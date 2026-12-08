import 'dart:async';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_service.dart';
import 'package:ballpen_shot/features/auto_track/domain/flight_trace.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

import 'synthetic_swing_source.dart';
import '../../support/table_test_runner.dart';

Future<AutoTrackResult> _analyze(SyntheticSwingScene scene) {
  final SyntheticSwingSource source = SyntheticSwingSource(scene);
  return const AutoTrackService().analyze(
    frameSource: source,
    audioSource: source,
    run: AutoTrackRun(),
  );
}

/// 확인된 타구의 임팩트 프레임 번호 목록
List<int> _confirmedFrames(AutoTrackResult result) => <int>[
  for (final AutoTrackCandidate shot in result.confirmedShots)
    (shot.impactTime.inMicroseconds * result.framesPerSecond / 1e6).round(),
];

void main() {
  testRows(
    '실제 타구 표: 프레임률·무음·발사 창 뒤에도 보이는 공',
    <String, FutureOr<void> Function()>{
      '발사 직후 점과 궤적 초안': () async {
        const SyntheticSwingScene scene = SyntheticSwingScene(
          impactTimes: <double>[2.0],
        );
        final AutoTrackResult result = await _analyze(scene);
        expect(result.confirmedShots, hasLength(1));
        expect(
          (_confirmedFrames(result).single - scene.impactFrame(2.0)).abs(),
          lessThanOrEqualTo(1),
        );
        final AutoTrackCandidate shot = result.confirmedShots.single;
        expect(shot.launchPoints.length, greaterThanOrEqualTo(4));
        expect(shot.hasTrajectoryDraft, isTrue);
        expect(shot.points.length, greaterThanOrEqualTo(5));
        // 초안은 공 위치에서 시작해 위로 올라감
        expect(shot.points.first.position.dy, closeTo(250 / 320, 0.02));
        expect(
          shot.points[2].position.dy,
          lessThan(shot.points.first.position.dy),
        );
      },
      for (final double framesPerSecond in <double>[30, 60, 120, 240])
        '${framesPerSecond.round()}fps 타구: 프레임 오차 1 이내, 솎아 읽기': () async {
          final SyntheticSwingScene scene = SyntheticSwingScene(
            framesPerSecond: framesPerSecond,
            durationSeconds: 3,
            impactTimes: const <double>[2.0],
          );
          final SyntheticSwingSource source = SyntheticSwingSource(scene);
          final AutoTrackResult result = await const AutoTrackService().analyze(
            frameSource: source,
            audioSource: source,
            run: AutoTrackRun(),
          );
          expect(result.confirmedShots, hasLength(1));
          expect(
            (_confirmedFrames(result).single - scene.impactFrame(2.0)).abs(),
            lessThanOrEqualTo(1),
          );
          // 240fps는 720프레임 중 일부만 읽음 (거친 표본 + 사라진 구간)
          if (framesPerSecond == 240) {
            expect(source.readFrameCount, lessThan(720 * 0.25));
          }
        },
      '무음 타구: 영상만으로 확인': () async {
        final AutoTrackResult result = await _analyze(
          const SyntheticSwingScene(
            impactTimes: <double>[2.0],
            hasAudio: false,
          ),
        );
        expect(result.confirmedShots, hasLength(1));
      },
      '발사 창 뒤에도 보이는 공: 끝까지 추적하고 궤적 초안이 마지막 추적 위치를 지남': () async {
        final AutoTrackResult analysis = await _analyze(
          const SyntheticSwingScene(
            framesPerSecond: 30,
            impactTimes: <double>[2.0],
            minimumFlyingRadius: 2,
          ),
        );
        final AutoTrackCandidate shot = analysis.confirmedShots.single;
        final FlightTrace trace = shot.flightTrace!;
        expect(trace.foundFrameCount, greaterThanOrEqualTo(3));
        final TrackedFrame lastFound = trace.frames.lastWhere(
          (TrackedFrame frame) => frame.isFound,
        );
        final Offset draftPosition = shot.points
            .firstWhere(
              (TrajectoryPoint point) =>
                  (point.time.inMicroseconds / 1e6 -
                          lastFound.position.timeSeconds)
                      .abs() <
                  0.001,
            )
            .position;
        expect(draftPosition.dy, closeTo(lastFound.position.y, 0.001));
      },
    },
  );

  testRows(
    '오검출 방지 표: 연습 스윙·디봇·남은 공·밀어낸 공은 타구가 아님',
    <String, FutureOr<void> Function()>{
      '연습 스윙 + 디봇(공 없음): 타구로 보지 않음': () async {
        final AutoTrackResult result = await _analyze(
          const SyntheticSwingScene(
            hasBall: false,
            practiceTimes: <double>[2.0],
          ),
        );
        expect(result.confirmedShots, isEmpty);
        expect(result.possibleShots, isEmpty);
      },
      '공이 남는 연습 스윙: 타구로 보지 않음': () async {
        final AutoTrackResult result = await _analyze(
          const SyntheticSwingScene(practiceTimes: <double>[2.0]),
        );
        expect(result.confirmedShots, isEmpty);
        expect(result.possibleShots, isEmpty);
      },
      '공을 천천히 밀어냄: 확인된 타구 없음': () async {
        final AutoTrackResult result = await _analyze(
          const SyntheticSwingScene(nudgeTime: 2.0),
        );
        expect(result.confirmedShots, isEmpty);
      },
      '연습 스윙 2번 뒤 타구: 타구 1개만 확인': () async {
        const SyntheticSwingScene scene = SyntheticSwingScene(
          durationSeconds: 6.5,
          practiceTimes: <double>[1.5, 3.2],
          impactTimes: <double>[5.0],
        );
        final AutoTrackResult result = await _analyze(scene);
        expect(result.confirmedShots, hasLength(1));
        expect(
          (_confirmedFrames(result).single - scene.impactFrame(5.0)).abs(),
          lessThanOrEqualTo(1),
        );
      },
    },
  );

  testRows(
    '타구 3번: 모두 확인하고 시간순, 고른 타격 순간은 그 타구만',
    <String, FutureOr<void> Function()>{
      '한 영상에 타구 3번: 3개 모두 확인하고 시간순으로 돌려줌': () async {
        const SyntheticSwingScene scene = SyntheticSwingScene(
          durationSeconds: 9,
          impactTimes: <double>[2.0, 4.5, 7.0],
        );
        final AutoTrackResult threeShotResult = await _analyze(scene);
        final List<int> frames = _confirmedFrames(threeShotResult);
        expect(frames, hasLength(3));
        for (final (int shotIndex, double impactTime)
            in scene.impactTimes.indexed) {
          expect(
            (frames[shotIndex] - scene.impactFrame(impactTime)).abs(),
            lessThanOrEqualTo(1),
          );
        }
        for (final AutoTrackCandidate shot in threeShotResult.confirmedShots) {
          expect(shot.hasTrajectoryDraft, isTrue);
        }
      },
      '고른 타격 순간(맞기 0.1초 전, 무음): 그 타구 1개만, 공이 남는 연습 스윙 순간은 타구 아님 (#313)':
          () async {
            const SyntheticSwingScene scene = SyntheticSwingScene(
              durationSeconds: 9,
              impactTimes: <double>[2.0, 4.5],
              practiceTimes: <double>[7.0],
              hasAudio: false,
            );
            Future<AutoTrackResult> analyzePicked(double pickedSeconds) {
              final SyntheticSwingSource source = SyntheticSwingSource(scene);
              return const AutoTrackService().analyze(
                frameSource: source,
                audioSource: source,
                run: AutoTrackRun(),
                pickedImpactTime: Duration(
                  milliseconds: (pickedSeconds * 1000).round(),
                ),
              );
            }

            final AutoTrackResult picked = await analyzePicked(4.4);
            expect(picked.confirmedShots, hasLength(1));
            expect(
              (_confirmedFrames(picked).single - scene.impactFrame(4.5)).abs(),
              lessThanOrEqualTo(1),
            );
            expect(picked.confirmedShots.single.hasTrajectoryDraft, isTrue);
            final AutoTrackResult practice = await analyzePicked(6.9);
            expect(practice.confirmedShots, isEmpty);
          },
    },
  );
}
