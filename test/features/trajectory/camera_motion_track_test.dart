import 'dart:convert';

import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_thumbnail_frame.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:ballpen_shot/features/trajectory/domain/scene_transform.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'camera_motion_test_factory.dart';

const double _tolerance = 1e-6;

void main() {
  testRows('카메라 움직임 표: 층 고르기, 왕복, 보간, 저장 호환', <String, void Function()>{
    '높이로 층 고름: 경계 위 먼 배경, 경계 + 전환 폭 아래 지면, 사이는 섞음': () {
      final CameraMotionTrack track = createShiftTrack();
      const Duration time = Duration(seconds: 1);
      final Offset sky = track.toFramePosition(const Offset(0.4, 0.3), time);
      expect(sky.dx, closeTo(0.5, _tolerance));
      expect(sky.dy, closeTo(0.3, _tolerance));
      final Offset ground = track.toFramePosition(const Offset(0.5, 0.9), time);
      expect(ground.dx, closeTo(0.6, _tolerance));
      expect(ground.dy, closeTo(0.97, _tolerance));
      // 높이 0.6: 지면 비중 (0.6 - 0.5) / 0.2 = 0.5
      final Offset blended = track.toFramePosition(
        const Offset(0.5, 0.6),
        time,
      );
      expect(blended.dx, closeTo((0.6 + 0.6) / 2, _tolerance));
      expect(blended.dy, closeTo((0.6 + 0.61) / 2, _tolerance));
    },
    '프레임 좌표 > 기준 좌표 > 프레임 좌표 왕복 (모든 높이)': () {
      final CameraMotionTrack track = createShiftTrack();
      for (final double y in <double>[0.1, 0.5, 0.55, 0.6, 0.69, 0.8, 1.2]) {
        for (final Duration time in <Duration>[
          Duration.zero,
          const Duration(milliseconds: 400),
          const Duration(seconds: 1),
        ]) {
          final Offset framePosition = Offset(0.3, y);
          final Offset back = track.toFramePosition(
            track.toReferencePosition(framePosition, time),
            time,
          );
          expect((back - framePosition).distance, lessThan(_tolerance));
        }
      }
    },
    '보관함 칸 착지 링: 카메라가 크게 움직인 샷은 생략, 조금 움직이거나 고정이면 그림': () {
      BallFlight flightWith(CameraMotionTrack? track) => BallFlight(
        points: const <TrajectoryPoint>[
          TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.9)),
          TrajectoryPoint(
            time: Duration(milliseconds: 300),
            position: Offset(0.5, 0.9),
          ),
        ],
        cameraMotion: track,
      );
      // createShiftTrack: 끝 프레임에서 착지 자리가 0.1 넘게 옮겨 보임
      expect(flightWith(createShiftTrack()).isLandingSameInThumbnail, isFalse);
      expect(flightWith(null).isLandingSameInThumbnail, isTrue);
      final CameraMotionTrack slightTrack = CameraMotionTrack(
        layerSplitRatio: 0.5,
        samples: <CameraMotionSample>[
          const CameraMotionSample(
            time: Duration.zero,
            far: SceneTransform.identity,
            ground: SceneTransform.identity,
          ),
          CameraMotionSample(
            time: const Duration(seconds: 1),
            far: createShift(0.02, 0.01),
            ground: createShift(0.02, 0.01),
          ),
        ],
      );
      expect(flightWith(slightTrack).isLandingSameInThumbnail, isTrue);
      // 보관함 사진 장면: 크게 움직인 샷은 끝 프레임, 그 외는 기본 장면(null)
      ShotContent contentWith(CameraMotionTrack? track) => ShotContent(
        flights: <BallFlight>[flightWith(track)],
        style: trajectoryPresets.first.style,
      );
      expect(
        ShotThumbnailFrame.desiredTimeOf(contentWith(createShiftTrack())),
        const Duration(seconds: 1),
      );
      expect(
        ShotThumbnailFrame.desiredTimeOf(contentWith(slightTrack)),
        isNull,
      );
      expect(ShotThumbnailFrame.desiredTimeOf(contentWith(null)), isNull);
    },
    '표본 사이는 보간, 범위 밖은 끝 값 유지': () {
      final CameraMotionTrack track = createShiftTrack();
      const Offset sky = Offset(0.4, 0.2);
      expect(
        track.toFramePosition(sky, const Duration(milliseconds: 500)).dx,
        closeTo(0.45, _tolerance),
      );
      expect(
        track.toFramePosition(sky, const Duration(seconds: 5)).dx,
        closeTo(0.5, _tolerance),
      );
    },
    '타구 JSON 왕복에 카메라 움직임 포함, 이전 형식(키 없음)은 화면 고정': () {
      final BallFlight flight = BallFlight(
        points: const <TrajectoryPoint>[
          TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.9)),
          TrajectoryPoint(
            time: Duration(milliseconds: 300),
            position: Offset(0.45, 0.4),
          ),
        ],
        impactTime: Duration.zero,
        cameraMotion: createShiftTrack(),
      );
      final BallFlight restored = BallFlight.fromJson(
        jsonDecode(jsonEncode(flight.toJson())),
      )!;
      expect(restored, flight);
      final Map<String, Object?> legacyJson = flight.toJson()
        ..remove('cameraMotion');
      final BallFlight legacy = BallFlight.fromJson(legacyJson)!;
      expect(legacy.cameraMotion, isNull);
      expect(legacy.points, flight.points);
      expect(
        legacy.toFramePosition(
          const Offset(0.5, 0.9),
          const Duration(seconds: 1),
        ),
        const Offset(0.5, 0.9),
      );
      expect(
        identical(legacy.pointsInFrameAt(Duration.zero), legacy.points),
        isTrue,
      );
    },
    '타구의 점·곡선 표본을 그 시각 프레임 좌표로 옮김': () {
      final BallFlight flight = BallFlight(
        points: const <TrajectoryPoint>[
          TrajectoryPoint(time: Duration.zero, position: Offset(0.4, 0.2)),
          TrajectoryPoint(
            time: Duration(milliseconds: 300),
            position: Offset(0.45, 0.3),
          ),
        ],
        cameraMotion: createShiftTrack(),
      );
      const Duration time = Duration(seconds: 1);
      expect(
        flight.pointsInFrameAt(time).first.position.dx,
        closeTo(0.5, _tolerance),
      );
      expect(
        flight.curveSamplesInFrameAt(time).first.dx,
        closeTo(0.5, _tolerance),
      );
    },
  });
}
