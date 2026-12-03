import 'impact_candidate.dart';

/// 추적 프레임 종류: linked 발사 직후 연결, found 예측 창에서 찾음, missed 못 찾아 예측으로 진행
enum TrackedFrameKind { linked, found, missed }

/// 추적 종료 사유: lost 연속 실패, leftFrame 예측이 화면 밖, videoEnd 영상 끝
enum FlightTrackEndReason { lost, leftFrame, videoEnd }

/// 추적 한 프레임: 시각, 공 위치(찾았으면 실제, 못 찾았으면 예측), 예측 창 (정규화 좌표)
class TrackedFrame {
  const TrackedFrame({
    required this.kind,
    required this.frameIndex,
    required this.position,
    required this.predictedX,
    required this.predictedY,
    required this.windowRadiusWidthFraction,
    this.areaPixels = 0,
  });

  final TrackedFrameKind kind;
  // 분석 구간 안 프레임 번호 (영상 시각은 position.timeSeconds)
  final int frameIndex;
  final TimedScreenPoint position;
  // 이 프레임에서 예측한 위치 (linked는 위치와 같음)
  final double predictedX;
  final double predictedY;
  // 예측 창 반지름 (프레임 너비 대비 비율, linked는 0)
  final double windowRadiusWidthFraction;
  // 잡은 물체 면적 (분석 해상도 픽셀, 놓친 프레임은 0)
  final int areaPixels;

  bool get isFound => kind != TrackedFrameKind.missed;
}

/// 공 추적 기록: 프레임별 추적 결과와 종료 사유 (디버그 표시·검증용)
class FlightTrace {
  const FlightTrace({required this.frames, required this.endReason});

  final List<TrackedFrame> frames;
  final FlightTrackEndReason endReason;

  int get linkedFrameCount => _countKind(TrackedFrameKind.linked);
  int get foundFrameCount => _countKind(TrackedFrameKind.found);
  int get missedFrameCount => _countKind(TrackedFrameKind.missed);

  /// 공 위치를 실제로 잡은 프레임 수 (발사 직후 연결 + 예측 창에서 찾음)
  int get trackedFrameCount => linkedFrameCount + foundFrameCount;

  /// 실제로 잡은 마지막 프레임 번호 (없으면 -1)
  int get lastTrackedFrameIndex {
    for (int index = frames.length - 1; index >= 0; index--) {
      if (frames[index].isFound) return frames[index].frameIndex;
    }
    return -1;
  }

  int _countKind(TrackedFrameKind kind) =>
      frames.where((TrackedFrame frame) => frame.kind == kind).length;
}
