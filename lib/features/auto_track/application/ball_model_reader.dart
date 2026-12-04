import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_color_region_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_read_planner.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_region_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';

/// 학습 모델 경로의 읽기: 저해상도 회색(카메라 보정)과 원본 컬러 영역, 묶음마다 취소 확인과 시간 제한
/// 요청은 한 번에 하나씩 차례로 (미리 읽기가 겹쳐도 디코더를 다투지 않게), 곧 읽을 프레임은 소스에 예고 (#166)
class BallModelReader {
  BallModelReader({
    required this.frameSource,
    required this.colorSource,
    required this.videoInfo,
    required this.sourceSize,
    required this.run,
    required this.chunkTimeout,
  });

  // 한 번에 요청하는 프레임 수: 저해상도, 원본 컬러 (원본은 소스가 다시 나눠 읽음)
  static const int motionChunkFrames = 15;
  static const int colorChunkFrames = 4;
  // 어드레스 창 보정용 저해상도 > 원본 배율 (1/4 은 손떨림 이동을 덜 잡아 정지 공이 띠에서 흐름 > 가짜 이탈,
  // 1/2 은 Python M1 보정과 0.3px 안: L4 jp_1128_130441, #148)
  static const int motionScale = 2;

  final SwingFrameSource frameSource;
  final SwingColorRegionSource colorSource;
  final SwingVideoInfo videoInfo;
  final SourceSize sourceSize;
  final AutoTrackRun run;
  final Duration chunkTimeout;
  // 마지막 요청이 끝나는 시점 (다음 요청은 그 뒤에 시작)
  Future<void> _previousRead = Future<void>.value();

  int get lastFrame => videoInfo.totalFrameCount - 1;

  /// 프레임 번호 목록 > 원본 1/2 회색 (카메라 보정용)
  Future<List<GrayFrame>> readMotionFrames(List<int> frameIndices) {
    final SwingVideoInfo motionInfo = SwingVideoInfo(
      framesPerSecond: videoInfo.framesPerSecond,
      durationSeconds: videoInfo.durationSeconds,
      analysisWidth: sourceSize.width ~/ motionScale,
      analysisHeight: sourceSize.height ~/ motionScale,
      videoStartSeconds: videoInfo.videoStartSeconds,
    );
    if (frameSource case final SwingFrameReadPlanner planner) {
      planner.planGrayFrames(frameIndices, motionInfo);
    }
    return _readChunks(
      frameIndices,
      motionChunkFrames,
      (List<int> chunk) => frameSource.readGrayFrames(chunk, motionInfo),
    );
  }

  /// 곧 readColorFrames 로 읽을 프레임 예고 (소스가 디코드 호출을 묶음, 결과 같음)
  void planColorFrames(List<int> frameIndices) {
    if (colorSource case final SwingFrameReadPlanner planner) {
      planner.planSourceFrames(frameIndices);
    }
  }

  /// 프레임 번호 목록 > 원본 해상도 영역 RGB (묶음마다 onChunk 로 넘겨 전체를 쌓지 않을 수 있음)
  Future<List<RgbPlane>> readColorFrames(
    List<int> frameIndices,
    PixelRegion region,
  ) => _readChunks(
    frameIndices,
    colorChunkFrames,
    (List<int> chunk) =>
        colorSource.readColorRegionFrames(chunk, videoInfo, region),
  );

  /// 묶음 단위 읽기 (앞 요청 뒤 시작, 묶음마다 시간 제한·진행률 작업 반영, 프레임 수가 다르면 실패, 읽기 시간은 modelRead 에 누적)
  Future<List<T>> _readChunks<T>(
    List<int> frameIndices,
    int chunkFrames,
    Future<List<T>> Function(List<int> chunk) read,
  ) {
    final Future<List<T>> frames = _previousRead.then(
      (_) => run.timeStage(
        'modelRead',
        () => _readChunksUntimed(frameIndices, chunkFrames, read),
      ),
    );
    // 실패한 요청도 끝난 것으로 보고 다음 요청 진행 (실패는 요청한 쪽에 전달)
    _previousRead = frames.then<void>((_) {}, onError: (Object _) {});
    return frames;
  }

  Future<List<T>> _readChunksUntimed<T>(
    List<int> frameIndices,
    int chunkFrames,
    Future<List<T>> Function(List<int> chunk) read,
  ) async {
    final List<T> frames = <T>[];
    for (int start = 0; start < frameIndices.length; start += chunkFrames) {
      final List<T> chunk = await run.guard(
        read(
          frameIndices.sublist(
            start,
            math.min(start + chunkFrames, frameIndices.length),
          ),
        ),
        chunkTimeout,
      );
      frames.addAll(chunk);
      // 읽은 프레임 수만큼 진행률 작업 반영
      run.completeWork(chunk.length);
    }
    if (frames.length != frameIndices.length) {
      throw const AutoTrackFailedException('model frame count mismatch');
    }
    return frames;
  }
}
