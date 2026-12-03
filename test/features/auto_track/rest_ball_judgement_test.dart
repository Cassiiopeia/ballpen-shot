import 'dart:async';
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/analysis_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_presence_meter.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_track_linker.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_object_evidence.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_object_judge.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'synthetic_swing_source.dart';

// 시험 프레임 크기 (분석 해상도 비율과 비슷한 세로 영상)
const int _frameWidth = 120;
const int _frameHeight = 200;
// 바닥 밝기와 공 밝기 (회색 단계)
const int _groundBrightness = 90;
const int _ballBrightness = 220;

/// 바닥 위에 밝은 사각 덩어리(공)를 그린 프레임 (left, top, 한 변 픽셀)
GrayFrame _frameWithBlob({
  required int left,
  required int top,
  required int side,
  double timeSeconds = 0,
}) {
  final Uint8List pixels = Uint8List(_frameWidth * _frameHeight)
    ..fillRange(0, _frameWidth * _frameHeight, _groundBrightness);
  for (int row = top; row < top + side; row++) {
    for (int column = left; column < left + side; column++) {
      pixels[row * _frameWidth + column] = _ballBrightness;
    }
  }
  return GrayFrame(
    width: _frameWidth,
    height: _frameHeight,
    pixels: pixels,
    timeSeconds: timeSeconds,
  );
}

void main() {
  testRows('정지 공 표: 위치·지름, 공 없음, 먼 2x2 공, 밀리는 공 따라가기', <
    String,
    FutureOr<void> Function()
  >{
    '정지한 공을 위치·지름과 함께 찾고, 공이 없으면 찾지 않음': () {
      List<GrayFrame> renderFrames(SyntheticSwingScene scene) {
        final SyntheticSwingSource source = SyntheticSwingSource(scene);
        return <GrayFrame>[
          for (int frameIndex = 0; frameIndex < 60; frameIndex += 6)
            GrayFrame(
              width: SyntheticSwingSource.frameWidth,
              height: SyntheticSwingSource.frameHeight,
              pixels: source.renderFrame(frameIndex),
              timeSeconds: frameIndex / 60,
            ),
        ];
      }

      final AnalysisSettings settings = AnalysisSettings.fromVideo(
        framesPerSecond: 60,
        durationSeconds: 1,
      );
      final List<RestBall> restBalls = RestBallFinder.find(
        renderFrames(const SyntheticSwingScene()),
        settings,
      );
      expect(restBalls, hasLength(1));
      expect(restBalls.single.centerX, closeTo(SyntheticSwingSource.ballX, 1));
      expect(restBalls.single.centerY, closeTo(SyntheticSwingSource.ballY, 1));
      expect(
        restBalls.single.diameter,
        closeTo(2 * SyntheticSwingSource.ballRadius, 1.5),
      );
      expect(
        RestBallFinder.find(
          renderFrames(const SyntheticSwingScene(hasBall: false)),
          settings,
        ),
        isEmpty,
      );
    },
    '3x3 열림에 지워지는 2x2 공도 정지 공으로 찾음': () {
      final List<GrayFrame> window = <GrayFrame>[
        for (int frameIndex = 0; frameIndex < 3; frameIndex++)
          _frameWithBlob(left: 60, top: 150, side: 2),
      ];
      final List<BallShape> shapes = RestBallFinder.scanWindow(window);
      expect(shapes, hasLength(1));
      expect(shapes.single.centerX, closeTo(60.5, 0.5));
      expect(shapes.single.centerY, closeTo(150.5, 0.5));
    },
    '따라가지 않으면 밀린 공을 놓치고 따라가면 계속 있음': () {
      const RestBall restBall = RestBall(
        centerX: 60,
        centerY: 150,
        diameter: 4,
        firstCoarseIndex: 0,
        endCoarseIndex: 3,
      );
      // 프레임마다 1px씩 밀려 4px까지 간 공 (보정 오차)
      final List<GrayFrame> driftingFrames = <GrayFrame>[
        for (int shift = 0; shift <= 4; shift++)
          _frameWithBlob(left: 59 + shift, top: 149, side: 3),
      ];

      final BallPresenceSeries fixed = BallPresenceMeter.measure(
        driftingFrames,
        restBall,
      )!;
      final BallPresenceSeries following = BallPresenceMeter.measure(
        driftingFrames,
        restBall,
        maximumDriftPixels: BallPresenceMeter.swingDriftPixels,
      )!;
      expect(fixed.presence.last, lessThan(0.5 * fixed.presence.first));
      expect(
        following.presence.last,
        greaterThan(0.9 * following.presence.first),
      );
    },
  });

  testRows('공이 아닌 물체 표: 신발·옷 무늬·작은 첫 덩어리', <String, FutureOr<void> Function()>{
    '홀로 놓인 공은 ball, 옷 옆의 밝은 덩어리(신발)는 공이 아님': () async {
      final SyntheticSwingSource source = SyntheticSwingSource(
        const SyntheticSwingScene(),
      );
      final GrayFrame frame = (await source.readGrayFrames(<int>[
        0,
      ], await source.readVideoInfo())).single;
      const RestBall ball = RestBall(
        centerX: SyntheticSwingSource.ballX,
        centerY: SyntheticSwingSource.ballY,
        diameter: 2 * SyntheticSwingSource.ballRadius,
        firstCoarseIndex: 0,
        endCoarseIndex: 1,
      );
      expect(RestObjectJudge.judge(frame, ball).kind, RestObjectKind.ball);
      // 공 위쪽에 어두운 바지, 오른쪽에 이어지는 밝은 신발 몸통
      final Uint8List shoePixels = Uint8List.fromList(frame.pixels);
      for (int row = 232; row < 262; row++) {
        for (int column = 78; column < 116; column++) {
          if (row < 246) shoePixels[row * frame.width + column] = 25;
          if (row >= 247 && row < 254 && column > 98) {
            shoePixels[row * frame.width + column] = 235;
          }
        }
      }
      expect(
        RestObjectJudge.judge(frame.withPixels(shoePixels), ball).kind,
        RestObjectKind.otherObject,
      );
      // 정지 위치가 4~5px 어긋나도 가까운 공을 찾아 판정 (#62)
      expect(
        RestObjectJudge.judge(frame, ball.movedBy(4, -4)).kind,
        RestObjectKind.ball,
      );
      // 옷 위 무늬(둘레 대부분 어두움)는 사라지기만 해도 후보 기준 미만
      const RestObjectJudgement clothingMark = RestObjectJudgement(
        contrast: 120,
        brightRingShare: 0.1,
        sectorSpread: 0.03,
        darkRingShare: 0.89,
        backgroundBrightness: 2,
        backgroundTexture: 1,
      );
      expect(
        ImpactConfidenceScorer.capForRestObject(
          confidence: 0.6,
          isLaunch: false,
          clickScore: 0.52,
          restObject: clothingMark,
        ),
        lessThan(ImpactConfidenceScorer.reviewConfidence),
      );
    },
    '첫 덩어리가 공 면적보다 훨씬 작으면 공이 아닌 물체': () {
      const RestBall restBall = RestBall(
        centerX: 100,
        centerY: 100,
        diameter: 6,
        firstCoarseIndex: 0,
        endCoarseIndex: 10,
      );
      LaunchTrackPoint point(int area) => LaunchTrackPoint(
        frameIndex: 1,
        centerX: 130,
        centerY: 90,
        alongDistance: 30,
        sideDistance: 0,
        area: area,
      );

      // 지름 6px 공 면적 약 28px
      expect(
        RestObjectEvidence.isFirstBlobBallSized(<LaunchTrackPoint>[
          point(50),
        ], restBall),
        isTrue,
      );
      expect(
        RestObjectEvidence.isFirstBlobBallSized(<LaunchTrackPoint>[
          point(10),
        ], restBall),
        isFalse,
      );
      expect(
        RestObjectEvidence.isFirstBlobBallSized(
          const <LaunchTrackPoint>[],
          restBall,
        ),
        isFalse,
      );
    },
    '확인된 공의 발사: 첫 4점이 연속 프레임이고 첫 덩어리가 공 절반 이상일 때만 믿음': () {
      const RestBall restBall = RestBall(
        centerX: 0,
        centerY: 0,
        diameter: 6,
        firstCoarseIndex: 0,
        endCoarseIndex: 0,
      );
      // 위로 뻗는 4점 (첫 점 면적, 점별 프레임 위치)
      List<LaunchTrackPoint> track(int firstArea, List<int> frameIndices) =>
          <LaunchTrackPoint>[
            for (int index = 0; index < frameIndices.length; index++)
              LaunchTrackPoint(
                frameIndex: frameIndices[index],
                centerX: 0,
                centerY: -10.0 * (index + 1),
                alongDistance: 10.0 * (index + 1),
                sideDistance: 0,
                area: index == 0 ? firstArea : 4,
              ),
          ];
      bool isCredible(int firstArea, List<int> frameIndices) =>
          RestObjectEvidence.isCredibleVerifiedLaunch(
            track(firstArea, frameIndices),
            restBall,
          );

      // 지름 6px 공 면적 약 28px
      expect(isCredible(20, <int>[1, 2, 3, 4]), isTrue);
      expect(isCredible(20, <int>[1, 2, 3, 4, 7]), isTrue);
      // 발사 직후 끊김, 점 부족, 파편 크기
      expect(isCredible(20, <int>[1, 2, 4, 5]), isFalse);
      expect(isCredible(20, <int>[1, 2, 3]), isFalse);
      expect(isCredible(5, <int>[1, 2, 3, 4]), isFalse);
    },
  });
}
