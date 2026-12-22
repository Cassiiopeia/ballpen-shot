import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 머리·착지·흐름 효과의 시간표: 영상 시각 > 효과 진행률 (편집 화면과 영상 저장이 같은 값)
/// 머리는 실제 비행 시간 동안, 착지는 착지로 볼 수 있는 끝(BallFlight.isLandingEnd)에서 한 번, 흐름은 출발부터 착지 뒤 한 바퀴까지
abstract final class TrajectoryAccentTiming {
  // 착지 효과 길이: 파동, 터짐
  static const Duration rippleDuration = Duration(milliseconds: 900);
  static const Duration burstDuration = Duration(milliseconds: 550);

  // 착지 자리 표시의 등장 길이 (#646)
  static const Duration landingMarkerDuration = Duration(milliseconds: 500);

  // 흐름 빛이 선 끝까지 한 번 지나가는 시간
  static const Duration flowSweepDuration = Duration(milliseconds: 1400);

  /// 머리가 날아가는 중인지 (출발 이후, 착지 전)
  static bool isHeadFlying(TrajectoryCurve curve, Duration time) =>
      !curve.isEmpty && time >= curve.startTime && time < curve.endTime;

  /// 착지 자리 등장 진행률 0..1 (착지 뒤 1에서 멈춤)
  static double landingMarkerProgressAt(TrajectoryCurve curve, Duration time) =>
      ((time - curve.endTime).inMicroseconds /
              landingMarkerDuration.inMicroseconds)
          .clamp(0.0, 1.0);

  /// 착지 효과 진행률 0..1 (착지 전·효과가 끝난 뒤·효과 없음·끝이 착지 아님은 null)
  static double? landingProgressAt(
    TrajectoryCurve curve,
    TrajectoryLandingEffect effect,
    Duration time, {
    bool isLandingEnd = true,
  }) {
    if (curve.isEmpty ||
        !isLandingEnd ||
        effect == TrajectoryLandingEffect.none) {
      return null;
    }
    if (time < curve.endTime) return null;
    final double progress =
        (time - curve.endTime).inMicroseconds /
        _landingDurationOf(effect).inMicroseconds;
    return progress < 1 ? progress : null;
  }

  /// 흐름 빛 위치 0..1 (출발 전·마지막 바퀴가 끝난 뒤는 null)
  /// 바퀴 단위로 끝나 빛이 선 중간에서 끊기지 않음
  static double? flowPhaseAt(TrajectoryCurve curve, Duration time) {
    if (curve.isEmpty || time < curve.startTime) return null;
    final int sweepMicroseconds = flowSweepDuration.inMicroseconds;
    final double elapsedSweeps =
        (time - curve.startTime).inMicroseconds / sweepMicroseconds;
    if (elapsedSweeps >= _flowSweepCountOf(curve)) return null;
    return elapsedSweeps - elapsedSweeps.floor();
  }

  /// 착지 뒤 효과 때문에 그림이 계속 변하는 시간 (영상 저장의 움직임 구간 연장)
  static Duration changeAfterLandingOf(
    TrajectoryCurve curve,
    TrajectoryStyle style, {
    bool isLandingEnd = true,
  }) {
    if (curve.isEmpty) return Duration.zero;
    final Duration effectSpan =
        style.landingEffect == TrajectoryLandingEffect.none
        ? Duration.zero
        : _landingDurationOf(style.landingEffect);
    // 착지 자리는 선이 남는 꼬리(전체 유지)에서만 착지 뒤에도 보임
    final Duration markerSpan = style.tail == TrajectoryTail.full
        ? landingMarkerDuration
        : Duration.zero;
    final Duration landingSpan = !isLandingEnd
        ? Duration.zero
        : effectSpan > markerSpan
        ? effectSpan
        : markerSpan;
    final Duration flowSpan = style.isFlowEnabled
        ? curve.startTime +
              flowSweepDuration * _flowSweepCountOf(curve) -
              curve.endTime
        : Duration.zero;
    return landingSpan > flowSpan ? landingSpan : flowSpan;
  }

  static Duration _landingDurationOf(TrajectoryLandingEffect effect) =>
      switch (effect) {
        TrajectoryLandingEffect.burst => burstDuration,
        TrajectoryLandingEffect.ripple ||
        TrajectoryLandingEffect.none => rippleDuration,
      };

  /// 흐름 바퀴 수: 비행 시간을 덮는 바퀴 + 착지 뒤 한 바퀴
  static int _flowSweepCountOf(TrajectoryCurve curve) =>
      ((curve.endTime - curve.startTime).inMicroseconds /
              flowSweepDuration.inMicroseconds)
          .ceil() +
      1;
}
