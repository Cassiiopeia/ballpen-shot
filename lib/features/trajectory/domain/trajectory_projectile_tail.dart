import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/weighted_polynomial_fit.dart';

/// 끌어 옮긴 착지까지의 예측 구간: 관측 끝의 위치·속도·가속도를 이어받는 시간 기준 곡선 (#602)
/// 3D 탄도 다시 맞춤(PerspectiveLandingTail)을 못 쓸 때의 2D 대체 꼬리 (#625)
/// 세로: 정점까지 중력 포물선 > 하강(상승 시간의 약 2.5배): 정점에서 0부터 빨라져 하강 앞 35%에서 일정 속도, 그 뒤로 빨라지지 않음
/// 가로: 관측 끝의 속도·가속도에 착지까지 필요한 만큼만 0에서 서서히 더함 (모서리·대각선 직선 없음)
class TrajectoryProjectileTail {
  const TrajectoryProjectileTail._({
    required this.start,
    required this.landing,
    required this.durationSeconds,
    required double horizontalSpeed,
    required double horizontalAcceleration,
    required double horizontalEndSpeed,
    required double verticalSpeed,
    required double gravity,
    required double apexSeconds,
    required double descentSeconds,
    required double apexY,
  }) : _horizontalSpeed = horizontalSpeed,
       _horizontalAcceleration = horizontalAcceleration,
       _horizontalEndSpeed = horizontalEndSpeed,
       _verticalSpeed = verticalSpeed,
       _gravity = gravity,
       _apexSeconds = apexSeconds,
       _descentSeconds = descentSeconds,
       _apexY = apexY;

  // 관측선을 이 비율 넘게 쓰는 착지(끝 근처 보정 0.996 등)는 관측 끝에서 곧바로 이어 붙임
  static const double minimumSeenRatio = 0.95;
  // 속도·휨을 재는 마지막 관측 점 수 (최소 3)
  static const int _fitPointCount = 8;
  static const int _minimumFitPointCount = 3;
  // 중력(화면 비율/초^2) 하한: 이보다 작으면 모양을 못 믿음
  static const double _minimumGravity = 0.05;
  // 가로 가속도 상한 (중력 대비): 잡음이 곡선을 흔들지 않게
  static const double _maximumHorizontalAccelerationPerGravity = 0.15;
  // 화면 하강 시간 / 화면 상승 시간: 뒤에서 본 공은 멀어져 하강이 길게 보임 (3D 엔진 드라이버 2.5, 7번 2.6, 피칭 3.0)
  static const double _descentToAscentTimeRatio = 2.5;
  // 상승 시간 하한 (초): 관측이 정점 가까이일 때 시간이 0으로 무너지지 않게
  static const double _minimumAscentSeconds = 0.4;
  // 낙차가 달라질 때 하강 시간 배율 범위 (낙차 제곱근 비례): 기준 하강 시간의 0.93~1.07배
  static const double _minimumDropTimeScale = 0.93;
  static const double _maximumDropTimeScale = 1.07;
  static const double _minimumDescentSeconds = 0.25;
  // 정점이 이보다 가까우면(초) 포물선 + 하강 곡선 대신 현재 상태에서 바로 착지로 잇는 5차식
  static const double _minimumApexAheadSeconds = 0.08;
  // 하강 속도가 0에서 일정 속도까지 오르는 구간 (하강 시간 비율): 정점에서 꺾이지 않고, 그 뒤로 빨라지지 않음
  static const double _descentRampShare = 0.35;
  // 착지 가로 속도 / 평균 가로 속도: 작을수록 끝이 곧게 내려꽂히는 둥근 어깨 (0이면 수직 착지)
  static const double _landingSpeedPerMeanSpeed = 0.5;
  // 중력을 못 믿을 때 세로 속도 상한 (중력 x 초): 정점에서 이 시간 이내
  static const double _untrustedSpeedPerGravitySeconds = 0.3;
  // 평균 가로 속도가 시작 속도의 이 비율보다 작으면 지나쳤다 되돌아와야 하는 착지
  static const double _overshootMeanPerStartSpeed = 0.5;
  // 방향이 이 각도(도) 넘게 꺾인 관측 점은 부딪힘으로 보고 그 앞은 속도 계산에 쓰지 않음
  static const double _bounceTurnDegrees = 60;
  // 부딪힘 판정에 쓰는 최소 구간 길이 (화면 비율): 잡음 흔들림 제외
  static const double _minimumBounceSegment = 0.004;

  final Offset start;
  final Offset landing;
  // 시작에서 착지까지 걸리는 시간 (초)
  final double durationSeconds;
  final double _horizontalSpeed;
  final double _horizontalAcceleration;
  // 착지에서의 가로 속도: 시작~착지 평균 속도 (되돌아 흔들리지 않게)
  final double _horizontalEndSpeed;
  final double _verticalSpeed;
  final double _gravity;
  // 정점까지 시간 (초, 음수면 이미 지남), 하강 시간, 정점 높이
  final double _apexSeconds;
  final double _descentSeconds;
  final double _apexY;

  /// 관측 끝(start)에서 landing까지의 곡선, 맞출 수 없으면 null (착지가 정점보다 높음·점 부족·중력 못 믿음)
  /// observed: 시간순 관측 점 (끝 = start 시각), shape: 정점까지 보여 주는 예측 꼬리 점 (중력 추정 보조, 비어도 됨)
  static TrajectoryProjectileTail? fit({
    required List<TrajectoryPoint> observed,
    required List<TrajectoryPoint> shape,
    required Offset start,
    required Offset landing,
  }) {
    final List<TrajectoryPoint> recent = _toRecentSmoothPoints(observed);
    if (recent.length < _minimumFitPointCount) return null;
    final Duration startTime = recent.last.time;
    final List<double>? horizontal = _fitHorizontal(recent, startTime);
    final List<double>? vertical = _fitVertical(recent, shape, startTime);
    if (horizontal == null || vertical == null) return null;
    final ({double gravity, double speed})? state = _toVerticalState(
      vertical: vertical,
      observed: observed,
      start: start,
      startTime: startTime,
    );
    if (state == null) return null;
    final double gravity = state.gravity;
    final double verticalSpeed = state.speed;
    // 정점 높이 (시작 기준 위로): 착지가 이보다 위면 닿을 수 없음
    final double apexY =
        start.dy - verticalSpeed * verticalSpeed / (2 * gravity);
    if (landing.dy <= apexY) return null;
    // 정점 시각: 2차식 정점과 관측에서 가장 높았던 점 중 나중 것 (눈에 보이는 정점 뒤에서 하강을 셈)
    final double apexSeconds = math.max(
      -verticalSpeed / gravity,
      _toHighestObservedSeconds(observed, startTime),
    );
    final double descentSeconds = _toDescentSeconds(
      observed: observed,
      startTime: startTime,
      apexSeconds: apexSeconds,
      apexY: apexY,
      landingY: landing.dy,
    );
    // 정점이 이미 지났으면(보이며 내려오는 중) 보이는 낙하 속도 그대로 착지까지 (원근으로 더 빨라지지 않음)
    final bool isFallingAlready =
        apexSeconds < _minimumApexAheadSeconds && verticalSpeed > 0;
    final double duration = math.max(
      _minimumDescentSeconds,
      isFallingAlready
          ? (landing.dy - start.dy) / verticalSpeed
          : apexSeconds + descentSeconds,
    );
    final double horizontalAcceleration = (2 * horizontal[2]).clamp(
      -gravity * _maximumHorizontalAccelerationPerGravity,
      gravity * _maximumHorizontalAccelerationPerGravity,
    );
    final double horizontalSpeed = horizontal[1];
    return TrajectoryProjectileTail._(
      start: start,
      landing: landing,
      durationSeconds: duration,
      horizontalSpeed: horizontalSpeed,
      horizontalAcceleration: horizontalAcceleration,
      horizontalEndSpeed: _toHorizontalEndSpeed(
        meanSpeed: (landing.dx - start.dx) / duration,
        startSpeed: horizontalSpeed,
      ),
      verticalSpeed: verticalSpeed,
      gravity: gravity,
      apexSeconds: apexSeconds,
      descentSeconds: descentSeconds,
      apexY: apexY,
    );
  }

  /// 가로 2차식 [위치, 속도, 휨/2]: 마지막 관측 점들
  static List<double>? _fitHorizontal(
    List<TrajectoryPoint> recent,
    Duration startTime,
  ) {
    return WeightedPolynomialFit.fitQuadratic(
      <double>[for (final TrajectoryPoint point in recent) point.position.dx],
      <double>[
        for (final TrajectoryPoint point in recent)
          (point.time - startTime).inMicroseconds /
              Duration.microsecondsPerSecond,
      ],
      List<double>.filled(recent.length, 1),
    );
  }

  /// 세로 중력·속도: 2차식 그대로, 휨을 못 믿으면(정점 근처) 관측 전체를 상승으로 보고 낙차/시간으로 추정, 못 구하면 null
  static ({double gravity, double speed})? _toVerticalState({
    required List<double> vertical,
    required List<TrajectoryPoint> observed,
    required Offset start,
    required Duration startTime,
  }) {
    final double fittedGravity = 2 * vertical[2];
    if (fittedGravity >= _minimumGravity) {
      return (gravity: fittedGravity, speed: vertical[1]);
    }
    final double observedSeconds = math.max(
      _minimumAscentSeconds,
      (startTime - observed.first.time).inMicroseconds /
          Duration.microsecondsPerSecond,
    );
    final double rise = observed.first.position.dy - start.dy;
    if (rise <= 0) return null;
    final double gravity = math.max(
      _minimumGravity,
      2 * rise / (observedSeconds * observedSeconds),
    );
    return (
      gravity: gravity,
      speed: vertical[1].clamp(
        -gravity * _untrustedSpeedPerGravitySeconds,
        gravity * _untrustedSpeedPerGravitySeconds,
      ),
    );
  }

  /// 관측에서 가장 높은(화면 y 최소) 점의 시각 (끝 점 기준 초, 0 이하)
  static double _toHighestObservedSeconds(
    List<TrajectoryPoint> observed,
    Duration startTime,
  ) {
    TrajectoryPoint highest = observed.first;
    for (final TrajectoryPoint point in observed) {
      if (point.position.dy < highest.position.dy) highest = point;
    }
    return (highest.time - startTime).inMicroseconds /
        Duration.microsecondsPerSecond;
  }

  /// 하강 시간: 상승 시간(발사 > 정점) x 비율 x 낙차 배율(낙차 제곱근 비례, 범위 제한)
  static double _toDescentSeconds({
    required List<TrajectoryPoint> observed,
    required Duration startTime,
    required double apexSeconds,
    required double apexY,
    required double landingY,
  }) {
    final double ascentSeconds = math.max(
      _minimumAscentSeconds,
      apexSeconds -
          (observed.first.time - startTime).inMicroseconds /
              Duration.microsecondsPerSecond,
    );
    final double risen = math.max(0.05, observed.first.position.dy - apexY);
    return math.max(
      _minimumDescentSeconds,
      ascentSeconds *
          _descentToAscentTimeRatio *
          math
              .sqrt((landingY - apexY) / risen)
              .clamp(_minimumDropTimeScale, _maximumDropTimeScale),
    );
  }

  /// 착지 가로 속도: 평균의 일부(끝이 곧게 내려꽂힘), 같은 쪽으로 가다 착지를 지나치는 경우는 0 (되돌아간 뒤 다시 휘돌지 않음)
  static double _toHorizontalEndSpeed({
    required double meanSpeed,
    required double startSpeed,
  }) {
    final bool isOvershooting =
        startSpeed * meanSpeed >= 0 &&
        meanSpeed.abs() < _overshootMeanPerStartSpeed * startSpeed.abs();
    if (isOvershooting) {
      return 0;
    }
    return _landingSpeedPerMeanSpeed * meanSpeed;
  }

  /// 마지막 부딪힘(방향이 급히 꺾인 곳) 뒤의 관측 점, 최대 8개: 부딪힘 앞 점이 속도 계산에 섞이지 않게
  static List<TrajectoryPoint> _toRecentSmoothPoints(
    List<TrajectoryPoint> observed,
  ) {
    int firstIndex = math.max(0, observed.length - _fitPointCount);
    for (int index = observed.length - 2; index >= firstIndex + 1; index--) {
      final Offset before =
          observed[index].position - observed[index - 1].position;
      final Offset after =
          observed[index + 1].position - observed[index].position;
      if (before.distance < _minimumBounceSegment ||
          after.distance < _minimumBounceSegment) {
        continue;
      }
      final double cosine =
          (before.dx * after.dx + before.dy * after.dy) /
          (before.distance * after.distance);
      if (math.acos(cosine.clamp(-1.0, 1.0)) * 180 / math.pi >
          _bounceTurnDegrees) {
        firstIndex = index;
        break;
      }
    }
    return observed.sublist(firstIndex);
  }

  /// 세로 2차식 [위치, 속도, 휨/2]: 관측 끝 점들 + 예측 꼬리의 정점까지 점 (정점 쪽 점이 중력을 안정시킴)
  static List<double>? _fitVertical(
    List<TrajectoryPoint> recent,
    List<TrajectoryPoint> shape,
    Duration startTime,
  ) {
    final List<TrajectoryPoint> samples = <TrajectoryPoint>[...recent];
    double previousY = recent.last.position.dy;
    for (final TrajectoryPoint point in shape) {
      samples.add(point);
      // 정점을 지난 첫 점까지
      if (point.position.dy > previousY) break;
      previousY = point.position.dy;
    }
    return WeightedPolynomialFit.fitQuadratic(
      <double>[for (final TrajectoryPoint point in samples) point.position.dy],
      <double>[
        for (final TrajectoryPoint point in samples)
          (point.time - startTime).inMicroseconds /
              Duration.microsecondsPerSecond,
      ],
      List<double>.filled(samples.length, 1),
    );
  }

  /// 진행 비율(0 시작, 1 착지) > 위치
  Offset positionAt(double progress) {
    if (progress >= 1) return landing;
    final double seconds = durationSeconds * progress.clamp(0.0, 1.0);
    return Offset(
      _toQuinticPosition(
        seconds: seconds,
        startPosition: start.dx,
        startSpeed: _horizontalSpeed,
        startAcceleration: _horizontalAcceleration,
        endPosition: landing.dx,
        endSpeed: _horizontalEndSpeed,
      ),
      _toVerticalPosition(seconds),
    );
  }

  /// 세로 위치: 정점이 앞에 있으면 포물선 > 하강 곡선, 아니면 현재 상태에서 착지로 잇는 5차식
  double _toVerticalPosition(double seconds) {
    if (_apexSeconds >= _minimumApexAheadSeconds) {
      if (seconds <= _apexSeconds) {
        return start.dy +
            _verticalSpeed * seconds +
            _gravity * seconds * seconds / 2;
      }
      final double unit = ((seconds - _apexSeconds) / _descentSeconds).clamp(
        0.0,
        1.0,
      );
      return _apexY + (landing.dy - _apexY) * _toDescentProgress(unit);
    }
    // 중력 가속을 잇지 않고 평균 속도로 끝남 (끝에서 빨라지지 않음)
    return _toQuinticPosition(
      seconds: seconds,
      startPosition: start.dy,
      startSpeed: _verticalSpeed,
      startAcceleration: 0,
      endPosition: landing.dy,
      endSpeed: (landing.dy - start.dy) / durationSeconds,
    );
  }

  // 하강 일정 속도 / 평균 하강 속도 (오르는 구간 넓이만큼 빠름)
  static const double _descentCruiseSpeedRatio =
      1 / (1 - _descentRampShare / 2);

  /// 하강 시간 비율 > 낙차 비율: 앞 _descentRampShare 동안 속도 0 > 일정 속도로 오르고 그 뒤 일정 (끝에서 빨라지지 않음)
  static double _toDescentProgress(double unit) => unit <= _descentRampShare
      ? _descentCruiseSpeedRatio * unit * unit / (2 * _descentRampShare)
      : _descentCruiseSpeedRatio * (unit - _descentRampShare / 2);

  /// 5차 에르미트: 시작 위치·속도·가속도와 끝 위치·속도를 잇고 끝 가속도 0 (이음새 가속도까지 연속)
  double _toQuinticPosition({
    required double seconds,
    required double startPosition,
    required double startSpeed,
    required double startAcceleration,
    required double endPosition,
    required double endSpeed,
  }) {
    final double span = durationSeconds;
    final double unit = seconds / span;
    final double u2 = unit * unit;
    final double u3 = u2 * unit;
    final double u4 = u3 * unit;
    final double u5 = u4 * unit;
    return (1 - 10 * u3 + 15 * u4 - 6 * u5) * startPosition +
        (unit - 6 * u3 + 8 * u4 - 3 * u5) * startSpeed * span +
        (u2 / 2 - 1.5 * u3 + 1.5 * u4 - u5 / 2) *
            startAcceleration *
            span *
            span +
        (10 * u3 - 15 * u4 + 6 * u5) * endPosition +
        (-4 * u3 + 7 * u4 - 3 * u5) * endSpeed * span;
  }
}
