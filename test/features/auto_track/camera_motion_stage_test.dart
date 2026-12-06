import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/camera_motion_stage.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_motion_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/camera_pose_linker.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/trajectory/domain/camera_motion_track.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'auto_track_test_factory.dart';
import 'synthetic_scene_source.dart';

const int _width = SyntheticSceneSource.width;
const int _height = SyntheticSceneSource.height;

/// 프레임마다 오른쪽 위로 움직이며 조금씩 확대하는 카메라
PlaneTransform _panningCamera(int frameIndex) => PlaneTransform.translation(
  3.0 * frameIndex,
  -2.0 * frameIndex,
).after(PlaneTransform.zoomAbout(1 + 0.004 * frameIndex, 270, 480));

/// 임팩트 0초, 점 0~0.9초 후보로 단계 실행 (영상 길이 = durationSeconds)
Future<CameraMotionTrack?> _runStage(
  SwingFrameSource source,
  double durationSeconds,
) async {
  final AutoTrackResult result = await CameraMotionStage.attach(
    trackedResult: createTestResult(confirmedTimes: <double>[0]),
    frameSource: source,
    videoInfo: SwingVideoInfo(
      framesPerSecond: SyntheticSceneSource.framesPerSecond,
      durationSeconds: durationSeconds,
      analysisWidth: 360,
      analysisHeight: 640,
    ),
    run: AutoTrackRun(),
    chunkTimeout: const Duration(minutes: 1),
  );
  return result.confirmedShots.single.cameraMotion;
}

/// 원본 px 거리: 저장한 움직임으로 옮긴 기준 점 <-> 참 카메라로 옮긴 점
double _errorPixels(CameraMotionTrack track, int frameIndex, Offset pixel) {
  final Offset moved = track.toFramePosition(
    Offset(pixel.dx / _width, pixel.dy / _height),
    Duration(microseconds: (frameIndex * 1e6 / 30).round()),
  );
  final ({double x, double y}) truth = _panningCamera(
    frameIndex,
  ).apply(pixel.dx, pixel.dy);
  return Offset(
    moved.dx * _width - truth.x,
    moved.dy * _height - truth.y,
  ).distance;
}

void main() {
  testRows('포즈 잇기 표: 두 층 맞음, 한 층 실패 대체, 둘 다 실패', <String, void Function()>{
    '두 층 모두 맞으면 그대로 쓰고 층 차이를 갱신': () {
      final CameraPose pose = (
        far: PlaneTransform.translation(4, 0),
        ground: PlaneTransform.translation(6, 1),
      );
      final (
        CameraPose? linked,
        CameraPoseLinkState state,
      ) = CameraPoseLinker.link(
        pose,
        CameraPoseLinker.initialState,
        isFarReliable: true,
        isGroundReliable: true,
      );
      expect(linked, pose);
      expect(state.layerOffset.apply(0, 0), (x: 2.0, y: 1.0));
    },
    '먼 배경만 실패하면 지면 + 층 차이로 대체하고 이후에도 계속 대체': () {
      final CameraPoseLinkState state = (
        layerOffset: PlaneTransform.translation(2, 1),
        isFarReplaced: false,
        isGroundReplaced: false,
      );
      final CameraPose pose = (
        far: PlaneTransform.translation(50, 50),
        ground: PlaneTransform.translation(10, 3),
      );
      final (
        CameraPose? linked,
        CameraPoseLinkState next,
      ) = CameraPoseLinker.link(
        pose,
        state,
        isFarReliable: false,
        isGroundReliable: true,
      );
      expect(linked!.far.apply(0, 0), (x: 8.0, y: 2.0));
      expect(next.isFarReplaced, isTrue);
      final (CameraPose? later, _) = CameraPoseLinker.link(
        pose,
        next,
        isFarReliable: true,
        isGroundReliable: true,
      );
      expect(later!.far.apply(0, 0), (x: 8.0, y: 2.0));
    },
    '두 층 모두 실패하면 버림(null), 상태는 그대로': () {
      final (
        CameraPose? linked,
        CameraPoseLinkState state,
      ) = CameraPoseLinker.link(
        CameraMotionEstimator.identityPose,
        CameraPoseLinker.initialState,
        isFarReliable: false,
        isGroundReliable: false,
      );
      expect(linked, isNull);
      expect(state, CameraPoseLinker.initialState);
    },
  });

  testRows(
    '카메라 움직임 단계 표: 이동·확대 추정, 맞춤 기준 교체, 실패 시 멈춤, 장면 못 읽는 소스',
    <String, Future<void> Function()>{
      '움직이는 카메라 > 기준 점을 그 시각 화면 자리로 옮김 (1px 안)': () async {
        final CameraMotionTrack track = (await _runStage(
          SyntheticSceneSource(cameraAt: _panningCamera),
          0.6,
        ))!;
        // 기준(0) + 3프레임 간격 5개 (3..15)
        expect(track.samples, hasLength(6));
        for (final int frameIndex in <int>[3, 7, 15]) {
          for (final Offset pixel in const <Offset>[
            Offset(270, 200),
            Offset(150, 800),
          ]) {
            expect(_errorPixels(track, frameIndex, pixel), lessThan(1));
          }
        }
      },
      '화면 폭보다 멀리 도는 카메라 > 맞춤 기준을 바꿔 끝까지 추정 (2px 안)': () async {
        // 프레임마다 24px > 0.9초에 650px (화면 폭 540px), 공을 따라 빠르게 도는 카메라 (#238)
        PlaneTransform fastPanningCamera(int frameIndex) =>
            PlaneTransform.translation(-24.0 * frameIndex, -3.0 * frameIndex);
        final CameraMotionTrack track = (await _runStage(
          SyntheticSceneSource(cameraAt: fastPanningCamera),
          1,
        ))!;
        expect(track.samples.last.time.inMilliseconds, greaterThan(850));
        for (final int frameIndex in <int>[9, 18, 27]) {
          final Offset moved = track.toFramePosition(
            const Offset(0.5, 0.5),
            Duration(microseconds: (frameIndex * 1e6 / 30).round()),
          );
          final ({double x, double y}) truth = fastPanningCamera(
            frameIndex,
          ).apply(270, 480);
          expect(
            Offset(moved.dx * _width - truth.x, moved.dy * _height - truth.y)
                .distance,
            lessThan(2),
          );
        }
      },
      '잡음 프레임이 이어지면 멈추고 마지막 믿을 수 있는 움직임 유지 (화면 고정)': () async {
        final CameraMotionTrack track = (await _runStage(
          SyntheticSceneSource(cameraAt: _panningCamera, noiseStartIndex: 10),
          1,
        ))!;
        expect(track.samples.last.time, const Duration(milliseconds: 300));
        expect(
          track.toFramePosition(
            const Offset(0.5, 0.2),
            const Duration(milliseconds: 900),
          ),
          track.toFramePosition(
            const Offset(0.5, 0.2),
            const Duration(milliseconds: 300),
          ),
        );
      },
      '장면을 못 읽는 소스는 카메라 움직임 없이 그대로': () async {
        final AutoTrackResult result = createTestResult(
          confirmedTimes: <double>[0],
        );
        final AutoTrackResult attached = await CameraMotionStage.attach(
          trackedResult: result,
          frameSource: FakeFrameOnlySource(),
          videoInfo: const SwingVideoInfo(
            framesPerSecond: 30,
            durationSeconds: 1,
            analysisWidth: 360,
            analysisHeight: 640,
          ),
          run: AutoTrackRun(),
          chunkTimeout: const Duration(minutes: 1),
        );
        expect(identical(attached, result), isTrue);
      },
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

/// 분석 해상도 프레임만 읽는 소스 (장면 읽기 계약 없음)
class FakeFrameOnlySource implements SwingFrameSource {
  @override
  Future<SwingVideoInfo> readVideoInfo() => throw UnimplementedError();

  @override
  Future<List<GrayFrame>> readGrayFrames(
    List<int> frameIndices,
    SwingVideoInfo videoInfo,
  ) => throw UnimplementedError();
}
