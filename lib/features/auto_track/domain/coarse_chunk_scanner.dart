import 'dart:typed_data';

import 'analysis_settings.dart';
import 'camera_shift_estimator.dart';
import 'gray_frame.dart';
import 'rest_ball_finder.dart';

/// 거친 탐색 묶음 입력: 방금 읽은 프레임 몇 장과 흔들림 보정 기준
class CoarseChunkInput {
  const CoarseChunkInput({
    required this.frames,
    required this.referencePixels,
    required this.startShiftX,
    required this.startShiftY,
  });

  // 정지 판정 창 크기의 배수만큼 (마지막 묶음은 남는 장수 그대로)
  final List<GrayFrame> frames;
  final Uint8List referencePixels;
  final int startShiftX;
  final int startShiftY;
}

/// 거친 탐색 묶음 결과: 흔들림 보정된 프레임과 창별 공 모양
class CoarseChunkResult {
  const CoarseChunkResult({
    required this.alignedFrames,
    required this.shapesByWindow,
  });

  final List<AlignedFrame> alignedFrames;
  final List<List<BallShape>> shapesByWindow;
}

/// 거친 탐색 묶음 처리: 흔들림 보정 > 창마다 정지 공 모양 찾기
/// 읽는 대로 묶음씩 처리해 진행률이 프레임 수에 비례해 움직이게 함
abstract final class CoarseChunkScanner {
  static CoarseChunkResult scan(CoarseChunkInput input) {
    final List<AlignedFrame> alignedFrames = <AlignedFrame>[];
    int shiftX = input.startShiftX, shiftY = input.startShiftY;
    for (final GrayFrame frame in input.frames) {
      final AlignedFrame aligned = CameraShiftEstimator.align(
        frame: frame,
        referencePixels: input.referencePixels,
        startShiftX: shiftX,
        startShiftY: shiftY,
      );
      shiftX = aligned.shiftX;
      shiftY = aligned.shiftY;
      alignedFrames.add(aligned);
    }
    const int windowFrames = AnalysisSettings.restWindowFrames;
    return CoarseChunkResult(
      alignedFrames: alignedFrames,
      shapesByWindow: <List<BallShape>>[
        for (
          int windowStart = 0;
          windowStart + windowFrames <= alignedFrames.length;
          windowStart += windowFrames
        )
          RestBallFinder.scanWindow(<GrayFrame>[
            for (
              int frameIndex = windowStart;
              frameIndex < windowStart + windowFrames;
              frameIndex++
            )
              alignedFrames[frameIndex].frame,
          ]),
      ],
    );
  }
}
