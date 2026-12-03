import 'dart:ui';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/video_export_plan.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import '../trajectory/camera_motion_test_factory.dart';

const Duration _oneSecond = Duration(seconds: 1);

/// 카메라 움직임이 있는 타구 (점은 기준 프레임 좌표, 위쪽 = 먼 배경 층)
BallFlight _createMovingCameraFlight() => BallFlight(
  impactTime: Duration.zero,
  points: const <TrajectoryPoint>[
    TrajectoryPoint(time: Duration.zero, position: Offset(0.3, 0.3)),
    TrajectoryPoint(
      time: Duration(milliseconds: 500),
      position: Offset(0.4, 0.2),
    ),
  ],
  cameraMotion: createShiftTrack(),
);

void main() {
  late ProviderContainer container;
  late EditorNotifier notifier;

  EditorState readState() => container.read(editorProvider);

  void resetWithMovingCameraFlight() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(editorProvider, (_, _) {});
    notifier = container.read(editorProvider.notifier)
      ..addFlights(<BallFlight>[_createMovingCameraFlight()]);
  }

  testRows(
    '카메라 움직임 편집 표: 찍기·옮기기·선 판정·자동 결과 변환·내보내기 구간',
    <String, void Function()>{
      '다른 시각에 찍은 점은 그 시각 화면 좌표 > 기준 좌표로 저장, 그 시각에 찍은 자리에 보임': () {
        resetWithMovingCameraFlight();
        notifier.addOrReplacePoint(_oneSecond, const Offset(0.6, 0.25));
        final TrajectoryPoint added = readState().points.last;
        // 1초 먼 배경 이동 (+0.1, 0)
        expect(added.position.dx, closeTo(0.5, 1e-6));
        expect(added.position.dy, closeTo(0.25, 1e-6));
        expect(
          readState().selectedFlight!
              .pointsInFrameAt(_oneSecond)
              .last
              .position
              .dx,
          closeTo(0.6, 1e-6),
        );
      },
      '보이는 시각에 끌어 옮긴 점도 그 시각 화면 자리에 남음': () {
        resetWithMovingCameraFlight();
        notifier.movePoint(
          0,
          const Offset(0.45, 0.35),
          displayTime: _oneSecond,
        );
        expect(readState().points.first.position.dx, closeTo(0.35, 1e-6));
        expect(readState().points.first.time, Duration.zero);
      },
      '선 판정은 보이는 시각 프레임의 선 기준': () {
        resetWithMovingCameraFlight();
        final CanvasViewTransform transform = CanvasViewTransform(
          viewportSize: const Size(400, 400),
          zoom: CanvasZoom.identity,
          isMirrored: false,
        );
        int? findAt(Offset viewportPosition, Duration displayTime) =>
            transform.findNearestFlightIndex(
              flights: readState().flights,
              viewportPosition: viewportPosition,
              hitRadius: 10,
              displayTime: displayTime,
            );
        // 기준 (0.3, 0.3) = 화면 (120, 120), 1초에는 (0.4, 0.3) = (160, 120)
        expect(findAt(const Offset(120, 120), Duration.zero), 0);
        expect(findAt(const Offset(120, 120), _oneSecond), isNull);
        expect(findAt(const Offset(160, 120), _oneSecond), 0);
      },
      '자동 감지 후보 점(각 시각 화면 좌표) <-> 저장 타구 점(기준 좌표) 왕복': () {
        final AutoTrackCandidate candidate = AutoTrackCandidate(
          impactTime: Duration.zero,
          confidence: 1,
          kind: ImpactCandidateKind.ballLaunch,
          points: const <TrajectoryPoint>[
            TrajectoryPoint(time: Duration.zero, position: Offset(0.5, 0.9)),
            TrajectoryPoint(time: _oneSecond, position: Offset(0.6, 0.2)),
          ],
          launchPoints: const <TrajectoryPoint>[],
          hasTrajectoryDraft: true,
          clickScore: 1,
          screenSpeedDiametersPerSecond: 0,
          launchSpeedMetersPerSecond: null,
          isSlowMotionSuspected: false,
          cameraMotion: createShiftTrack(),
        );
        final BallFlight flight = AutoTrackFlightMapper.toFlight(candidate);
        expect(flight.cameraMotion, candidate.cameraMotion);
        expect(flight.points.last.position.dx, closeTo(0.5, 1e-6));
        final AutoTrackCandidate back =
            AutoTrackFlightMapper.toConfirmedCandidate(flight);
        for (final (int index, TrajectoryPoint point) in back.points.indexed) {
          expect(
            (point.position - candidate.points[index].position).distance,
            lessThan(1e-6),
          );
        }
      },
      '내보내기: 카메라 움직임 구간도 그림이 바뀜 (전체 경로·페이드 끔)': () {
        final List<BallFlight> flights = <BallFlight>[
          _createMovingCameraFlight(),
        ];
        final VideoExportPlan fullPathPlan = VideoExportPlan.build(
          flights: flights,
          style: TrajectoryStyle.fallback,
          isFullPathVisible: true,
          videoDuration: const Duration(seconds: 4),
          videoFramesPerSecond: 30,
          fadeOutDuration: TrajectoryFadeOut.duration,
        );
        // 움직임 구간 0~1초는 프레임 간격(30장 이상, 반올림 자투리 포함), 그 뒤는 끝 모습 한 장
        expect(fullPathPlan.slots.length, greaterThan(30));
        expect(fullPathPlan.slots.last.startTime, _oneSecond);
        expect(fullPathPlan.slots.last.sampleTime, _oneSecond);
        final VideoExportPlan holdingPlan = VideoExportPlan.build(
          flights: <BallFlight>[
            _createMovingCameraFlight().withPoints(const <TrajectoryPoint>[
              TrajectoryPoint(time: Duration.zero, position: Offset(0.3, 0.3)),
              TrajectoryPoint(
                time: Duration(milliseconds: 200),
                position: Offset(0.4, 0.2),
              ),
            ]),
          ],
          style: TrajectoryStyle.fallback.copyWith(isFadeOutEnabled: false),
          isFullPathVisible: false,
          videoDuration: const Duration(seconds: 4),
          videoFramesPerSecond: 30,
          fadeOutDuration: TrajectoryFadeOut.duration,
        );
        // 마지막 점(0.2초) 뒤에도 카메라 움직임 끝(1초)까지 움직임 구간
        expect(holdingPlan.slots.last.startTime, _oneSecond);
        expect(holdingPlan.slots.length, greaterThan(20));
      },
    },
  );
}
