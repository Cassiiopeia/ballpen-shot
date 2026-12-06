import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/application/stage_time_limit.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/scene_cut_detector.dart';

/// 장면 컷 프레임 찾기 (#177): 분석 해상도 프레임을 솎아 읽어 컷 위치 > 그 사이 프레임만 다시 읽어 정확한 첫 프레임
/// 컷 판정은 SceneCutDetector (편집 영상의 화면 전환, 카메라 이동은 컷 아님)
abstract final class SceneCutReader {
  // 솎아 읽는 간격 목표 (초당 프레임 수): 한 장면 안 0.1초 변화는 분포 차이가 작아 컷으로 보지 않음
  static const double sampledFramesPerSecond = 10;
  // 한 번에 읽는 프레임 수
  static const int chunkFrameCount = 16;

  /// firstFrame 뒤 ~ lastFrame 안 새 장면 첫 프레임 번호 (없으면 null, 시간 상한은 묶음마다 확인)
  static Future<int?> findCutFrameOrNull({
    required SwingFrameSource frameSource,
    required SwingVideoInfo videoInfo,
    required AutoTrackRun run,
    required Duration chunkTimeout,
    required int firstFrame,
    required int lastFrame,
    StageTimeLimit? timeLimit,
  }) async {
    if (lastFrame <= firstFrame) return null;
    final int stride = math.max(
      1,
      (videoInfo.framesPerSecond / sampledFramesPerSecond).round(),
    );
    final List<int> sampledFrames = <int>[
      for (int frame = firstFrame; frame < lastFrame; frame += stride) frame,
      lastFrame,
    ];
    // 솎아 읽기: 묶음 경계를 이어 비교 (앞 묶음 마지막 장 + 이번 묶음)
    GrayFrame? previous;
    for (
      int start = 0;
      start < sampledFrames.length;
      start += chunkFrameCount
    ) {
      final List<int> chunk = sampledFrames.sublist(
        start,
        math.min(sampledFrames.length, start + chunkFrameCount),
      );
      final List<GrayFrame> frames = await run.guard(
        frameSource.readGrayFrames(chunk, videoInfo),
        chunkTimeout,
      );
      run.throwIfCancelled();
      timeLimit?.throwIfExceeded();
      final List<GrayFrame> compared = <GrayFrame>[?previous, ...frames];
      final int? cutPosition = SceneCutDetector.findFirstCut(
        compared,
        fromIndex: 0,
      );
      if (cutPosition != null) {
        final int offset = previous == null ? 0 : 1;
        final int cutFrame = chunk[cutPosition - offset];
        final int beforeFrame = cutPosition - offset - 1 >= 0
            ? chunk[cutPosition - offset - 1]
            : sampledFrames[start - 1];
        return _refineCutFrame(
          frameSource,
          videoInfo,
          run,
          chunkTimeout,
          beforeFrame,
          cutFrame,
        );
      }
      if (frames.isNotEmpty) previous = frames.last;
    }
    return null;
  }

  /// 컷 앞 프레임 ~ 컷 뒤 프레임 사이를 모두 읽어 새 장면 첫 프레임
  static Future<int> _refineCutFrame(
    SwingFrameSource frameSource,
    SwingVideoInfo videoInfo,
    AutoTrackRun run,
    Duration chunkTimeout,
    int beforeFrame,
    int cutFrame,
  ) async {
    if (cutFrame - beforeFrame <= 1) return cutFrame;
    final List<int> frameIndices = <int>[
      for (int frame = beforeFrame; frame <= cutFrame; frame++) frame,
    ];
    final List<GrayFrame> frames = await run.guard(
      frameSource.readGrayFrames(frameIndices, videoInfo),
      chunkTimeout,
    );
    final int? position = SceneCutDetector.findFirstCut(frames, fromIndex: 0);
    return position == null ? cutFrame : frameIndices[position];
  }
}
