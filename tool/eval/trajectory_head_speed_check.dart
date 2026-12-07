import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/point_handle_geometry.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

import 'trajectory_head_speed_report.dart';

export 'trajectory_head_speed_report.dart';

/// 선 머리 화면 속도 검사 (#133): 영상 프레임마다 머리 위치 > 프레임 간 이동 거리 > 급변·감속 중 재가속 판정
/// 머리 위치는 앱 재생과 같은 BallFlight.curve 진행률 > 그 시각 프레임 좌표 (카메라 움직임 반영)
/// 거리 단위: 짧은 변 1080 기준 픽셀 / 프레임. PC 평가 하네스·flutter test 공용 (앱 코드 아님)
abstract final class TrajectoryHeadSpeedCheck {
  // 급변: 인접 프레임 속도비 상한 (합격 조건 #133)
  static const double suddenChangeRatio = 1.5;
  // 감속 구간(발사 > 화면 최고점) 재가속: 그때까지 최저 속도 대비 상한
  static const double reaccelerationRatio = 1.5;
  // 이보다 느린 두 프레임끼리는 비율을 보지 않음 (눈에 안 보이는 미세 이동, 짧은 변 1080 기준 px/프레임)
  static const double noticeableSpeedPixelsPerFrame = 1;
  // 이음매로 볼 거리: 외삽 시작·가상 구간 경계 앞뒤 프레임 수
  static const int seamFrameMargin = 2;
  // 발사 직후 제외 이동 수 (임팩트 프레임부터, 판정에서 뺌): 멀어지는 공 화면 이동 ∝ 1/거리
  // > m번째 인접비 = (m+1+e)/(m-1+e), e > -1 (발사가 임팩트 프레임 안) > m >= (r+1)/(r-1)+1 이면 r 이하
  // 잡음 없는 원근 비행 27,033편(30~240fps) 최대 위반 이동 5 (#133)
  static final int launchMoveCount =
      ((suddenChangeRatio + 1) / (suddenChangeRatio - 1)).ceil() + 1;
  static const double _shortSideReferencePixels = 1080;

  /// 타구 > 프레임별 머리 속도와 판정 (점 2개 미만·곡선이 한 시각이면 프레임 0개 보고)
  static TrajectoryHeadSpeedReport measure(
    BallFlight flight, {
    required double framesPerSecond,
    required int frameWidthPixels,
    required int frameHeightPixels,
  }) {
    final List<Offset> headPositions = _readHeadPositions(
      flight,
      framesPerSecond,
    );
    // 정규화 좌표 > 짧은 변 1080 기준 픽셀
    final double scale =
        _shortSideReferencePixels /
        math.min(frameWidthPixels, frameHeightPixels);
    final List<double> speeds = <double>[
      for (int index = 1; index < headPositions.length; index++)
        Offset(
          (headPositions[index].dx - headPositions[index - 1].dx) *
              frameWidthPixels *
              scale,
          (headPositions[index].dy - headPositions[index - 1].dy) *
              frameHeightPixels *
              scale,
        ).distance,
    ];
    final int apexFrameIndex = _findTopmostFrameIndex(headPositions);
    HeadSpeedEventLocation locate(int speedIndex) =>
        _locate(flight, framesPerSecond, speedIndex);
    return TrajectoryHeadSpeedReport(
      startTime: flight.curve.startTime,
      framesPerSecond: framesPerSecond,
      speedsPixelsPerFrame: speeds,
      apexFrameIndex: apexFrameIndex,
      suddenChanges: _findSuddenChanges(speeds, locate),
      reaccelerations: _findReaccelerations(speeds, apexFrameIndex, locate),
      offscreenFrameCount: headPositions
          .where(
            (Offset position) => !PointHandleGeometry.isInsideFrame(position),
          )
          .length,
      hasOffscreenReentry: _hasOffscreenReentry(headPositions),
    );
  }

  /// 곡선 시작부터 끝(장면 컷이면 그 시각까지) 프레임 시각마다 머리 프레임 좌표 (정규화)
  static List<Offset> _readHeadPositions(
    BallFlight flight,
    double framesPerSecond,
  ) {
    final TrajectoryCurve curve = flight.curve;
    if (curve.isEmpty || curve.endTime <= curve.startTime) return <Offset>[];
    final Duration endTime =
        flight.visibleUntil != null && flight.visibleUntil! < curve.endTime
        ? flight.visibleUntil!
        : curve.endTime;
    final double frameMicroseconds =
        Duration.microsecondsPerSecond / framesPerSecond;
    final List<Offset> positions = <Offset>[];
    for (int frameIndex = 0; ; frameIndex++) {
      final Duration time =
          curve.startTime +
          Duration(microseconds: (frameIndex * frameMicroseconds).round());
      if (time > endTime) break;
      positions.add(flight.toFramePosition(curve.positionAt(time)!, time));
    }
    return positions;
  }

  /// 화면 최고점(y 최소) 프레임 번호 (없으면 -1)
  static int _findTopmostFrameIndex(List<Offset> positions) {
    int topmostIndex = -1;
    for (int index = 0; index < positions.length; index++) {
      if (topmostIndex < 0 ||
          positions[index].dy < positions[topmostIndex].dy) {
        topmostIndex = index;
      }
    }
    return topmostIndex;
  }

  /// 이동 번호 > 위치 (우선순위: 발사 직후 > 이음매 > 가상 구간 > 외삽 꼬리 > 관측)
  static HeadSpeedEventLocation _locate(
    BallFlight flight,
    double framesPerSecond,
    int speedIndex,
  ) {
    if (speedIndex < launchMoveCount) return HeadSpeedEventLocation.launch;
    final Duration startTime = flight.curve.startTime;
    // 이동이 끝나는 프레임 시각
    final Duration time =
        startTime +
        Duration(
          microseconds:
              ((speedIndex + 1) *
                      Duration.microsecondsPerSecond /
                      framesPerSecond)
                  .round(),
        );
    final Duration seamMargin = Duration(
      microseconds:
          (seamFrameMargin * Duration.microsecondsPerSecond / framesPerSecond)
              .round(),
    );
    bool isNear(Duration seamTime) => (time - seamTime).abs() <= seamMargin;
    final List<Duration> seamTimes = <Duration>[
      if (flight.extrapolatedTail case final tail?) tail.start,
      for (final TrajectoryVirtualSpan span
          in flight.virtualSpans) ...<Duration>[span.start, span.end],
    ];
    if (seamTimes.any(isNear)) return HeadSpeedEventLocation.seam;
    if (flight.virtualSpans.any(
      (TrajectoryVirtualSpan span) => span.isStrictlyInside(time),
    )) {
      return HeadSpeedEventLocation.virtualSpan;
    }
    if (flight.extrapolatedTail?.isExtrapolated(time) ?? false) {
      return HeadSpeedEventLocation.extrapolatedTail;
    }
    return HeadSpeedEventLocation.observed;
  }

  /// 인접 속도비 > 상한인 곳 (둘 다 미세 이동이면 제외)
  static List<HeadSpeedEvent> _findSuddenChanges(
    List<double> speeds,
    HeadSpeedEventLocation Function(int speedIndex) locate,
  ) {
    final List<HeadSpeedEvent> events = <HeadSpeedEvent>[];
    for (int index = 1; index < speeds.length; index++) {
      final double faster = math.max(speeds[index], speeds[index - 1]);
      final double slower = math.min(speeds[index], speeds[index - 1]);
      if (faster < noticeableSpeedPixelsPerFrame) continue;
      final double ratio = slower <= 0 ? double.infinity : faster / slower;
      if (ratio <= suddenChangeRatio) continue;
      events.add(
        HeadSpeedEvent(
          speedIndex: index,
          ratio: ratio,
          previousSpeed: speeds[index - 1],
          speed: speeds[index],
          location: locate(index),
        ),
      );
    }
    return events;
  }

  /// 발사 직후 뒤 > 화면 최고점 사이에서 그때까지 최저 속도보다 상한 넘게 빨라진 곳 (최저점 갱신 전까지 1회만 셈)
  /// 발사 직후는 최저 속도 기준에서도 뺌 (발사가 프레임 끝이면 첫 이동이 짧아 이후 재가속을 가림)
  static List<HeadSpeedEvent> _findReaccelerations(
    List<double> speeds,
    int apexFrameIndex,
    HeadSpeedEventLocation Function(int speedIndex) locate,
  ) {
    final List<HeadSpeedEvent> events = <HeadSpeedEvent>[];
    final int lastSpeedIndex = math.min(apexFrameIndex - 1, speeds.length - 1);
    double slowestSpeed = double.infinity;
    bool isReportedSinceSlowest = false;
    for (int index = launchMoveCount; index <= lastSpeedIndex; index++) {
      final double speed = speeds[index];
      if (speed < slowestSpeed) {
        slowestSpeed = speed;
        isReportedSinceSlowest = false;
        continue;
      }
      if (isReportedSinceSlowest || speed < noticeableSpeedPixelsPerFrame) {
        continue;
      }
      final double ratio = slowestSpeed <= 0
          ? double.infinity
          : speed / slowestSpeed;
      if (ratio <= reaccelerationRatio) continue;
      isReportedSinceSlowest = true;
      events.add(
        HeadSpeedEvent(
          speedIndex: index,
          ratio: ratio,
          previousSpeed: slowestSpeed,
          speed: speed,
          location: locate(index),
        ),
      );
    }
    return events;
  }

  /// 화면 안 > 밖 > 다시 안 (화면 위로 나갔다 들어오는 타구 등)
  static bool _hasOffscreenReentry(List<Offset> positions) {
    bool hasBeenInside = false;
    bool hasLeftAfterInside = false;
    for (final Offset position in positions) {
      final bool isInside = PointHandleGeometry.isInsideFrame(position);
      if (isInside && hasLeftAfterInside) return true;
      if (isInside) hasBeenInside = true;
      if (!isInside && hasBeenInside) hasLeftAfterInside = true;
    }
    return false;
  }
}
