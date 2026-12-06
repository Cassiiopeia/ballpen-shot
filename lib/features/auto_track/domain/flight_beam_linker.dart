import 'dart:math' as math;

import 'flight_dot_settings.dart';
import 'flight_dot_types.dart';

/// 가설 하나 (점은 부모를 가리키는 사슬: 늘릴 때 복사 없음)
class _Beam {
  const _Beam({
    required this.score,
    required this.chain,
    required this.length,
    required this.lastFrame,
    required this.lastX,
    required this.lastY,
    required this.velocityX,
    required this.velocityY,
    required this.misses,
    required this.polarity,
  });

  final double score;
  final _Chain? chain;
  final int length;
  final int lastFrame;
  final double lastX;
  final double lastY;
  // 속도 (시작 전 가설은 null)
  final double? velocityX, velocityY;
  final int misses;
  // 마지막 점 부호 (+1 밝은 점, -1 어두운 점, 0 아직 없음)
  final int polarity;

  bool get hasStarted => velocityX != null;
}

class _Chain {
  const _Chain(this.point, this.parent);

  final LinkedFlightDot point;
  final _Chain? parent;
}

/// 빔 탐색 추적기 하나: 프레임을 시간순으로 넣으면 가설을 늘리고 모든 가설이 끝나면 멈춤
class FlightBeamTracker {
  FlightBeamTracker({
    required this.ballX,
    required this.ballY,
    required int impactFrame,
    this.seed,
    this.beamWidth = FlightDotSettings.beamWidth,
  }) : _beams = <_Beam>[
         FlightBeamLinker._startBeam(ballX, ballY, impactFrame, seed),
       ];

  final double ballX;
  final double ballY;
  final FlightSeed? seed;
  final int beamWidth;
  List<_Beam> _beams;
  // 놓침 상한으로 끝난 가설 중 최고 점수 (#238): 공을 놓친 뒤 잡음으로 이어 간 가설만 살아남아도 공 경로를 후보로 남김
  _Beam? _bestRetired;
  bool isTerminated = false;

  /// 프레임 하나의 후보로 가설 늘리기 (고정 시작점 이전·멈춘 뒤는 무시)
  void step(int frameIndex, List<FlightDot> candidates) {
    if (isTerminated || (seed != null && frameIndex <= seed!.frameIndex)) {
      return;
    }
    _retireExhausted();
    final List<_Beam> extended = <_Beam>[
      for (final _Beam beam in _beams)
        ...FlightBeamLinker._extend(beam, frameIndex, candidates, ballX, ballY),
    ];
    final List<_Beam> kept = FlightBeamLinker._prune(extended, beamWidth);
    if (kept.isEmpty) {
      // 모든 가설 종료 = 추적 끝 (직전 가설 유지)
      isTerminated = true;
      return;
    }
    _beams = kept;
  }

  /// 놓침 상한에 닿은 가설(이번 순번에 놓침으로 더 못 늘림)은 끝난 가설로 보관 (최고 점수만)
  void _retireExhausted() {
    for (final _Beam beam in _beams) {
      if (!beam.hasStarted ||
          beam.misses < FlightDotSettings.maximumConsecutiveMisses) {
        continue;
      }
      if (_bestRetired == null || beam.score > _bestRetired!.score) {
        _bestRetired = beam;
      }
    }
  }

  /// 점수 최대 가설의 경로
  FlightLink get link {
    final _Beam best = _beams.reduce(
      (_Beam first, _Beam second) =>
          second.score > first.score ? second : first,
    );
    return (
      points: FlightBeamLinker._unwind(best.chain),
      isTerminated: isTerminated,
    );
  }

  /// 놓침 상한으로 끝난 가설 중 최고 점수의 경로 (없으면 null): 경로 선택에서 살아 있는 경로와 함께 비교
  FlightLink? get retiredLink => _bestRetired == null
      ? null
      : (
          points: FlightBeamLinker._unwind(_bestRetired!.chain),
          isTerminated: true,
        );

  /// 프레임에서 후보를 찾을 원 (시작한 가설만, 멈췄으면 없음)
  List<GateCircle> gatesAt(int frameIndex) => <GateCircle>[
    if (!isTerminated)
      for (final _Beam beam in _beams)
        if (beam.hasStarted) FlightBeamLinker._gate(beam, frameIndex),
  ];
}

/// 빔 탐색 내부 단계: 시작, 확장, 문, 가지치기 (예측 위치 문 안 후보만 잇고 놓침·거리·부호 전환 벌점)
abstract final class FlightBeamLinker {
  /// 첫 가설: 임팩트 지점(시작 전) 또는 고정 시작점 (임팩트 지점 > 시작점 평균 속도로 출발)
  static _Beam _startBeam(
    double ballX,
    double ballY,
    int impactFrame,
    FlightSeed? seed,
  ) {
    if (seed == null) {
      return _Beam(
        score: 0,
        chain: null,
        length: 0,
        lastFrame: impactFrame,
        lastX: ballX,
        lastY: ballY,
        velocityX: null,
        velocityY: null,
        misses: 0,
        polarity: 0,
      );
    }
    final int elapsed = seed.frameIndex - impactFrame;
    return _Beam(
      score: 0,
      chain: _Chain((frameIndex: seed.frameIndex, dot: seed.dot), null),
      length: 1,
      lastFrame: seed.frameIndex,
      lastX: seed.dot.x,
      lastY: seed.dot.y,
      velocityX: (seed.dot.x - ballX) / elapsed,
      velocityY: (seed.dot.y - ballY) / elapsed,
      misses: 0,
      polarity: 0,
    );
  }

  /// 가설 하나 > 놓침 가설 + 문 안 후보마다 늘린 가설
  static List<_Beam> _extend(
    _Beam beam,
    int frameIndex,
    List<FlightDot> candidates,
    double ballX,
    double ballY,
  ) {
    final int elapsed = frameIndex - beam.lastFrame;
    final List<_Beam> extended = <_Beam>[];
    // 놓침 가설: 시작 전에는 첫 검출 허용 구간 동안 벌점 없이 유지 (빠른 초반 공은 번져서 안 잡힐 수 있음)
    if (!beam.hasStarted) {
      if (elapsed < FlightDotSettings.firstDetectionMaximumFrames) {
        extended.add(_missed(beam, 0));
      }
    } else if (beam.misses < FlightDotSettings.maximumConsecutiveMisses) {
      extended.add(_missed(beam, FlightDotSettings.missPenalty));
    }
    for (final FlightDot dot in candidates) {
      final double? distance = beam.hasStarted
          ? _gatedDistance(beam, dot, frameIndex)
          : (_isInFirstCone(dot, ballX, ballY, beam, elapsed) ? 0 : null);
      if (distance == null) continue;
      extended.add(_appended(beam, frameIndex, dot, elapsed, distance, ballY));
    }
    return extended;
  }

  static _Beam _missed(_Beam beam, double penalty) => _Beam(
    score: beam.score - penalty,
    chain: beam.chain,
    length: beam.length,
    lastFrame: beam.lastFrame,
    lastX: beam.lastX,
    lastY: beam.lastY,
    velocityX: beam.velocityX,
    velocityY: beam.velocityY,
    misses: beam.misses + 1,
    polarity: beam.polarity,
  );

  /// 첫 검출: 공 위쪽 원뿔 안, 프레임당 최대 이동 안
  static bool _isInFirstCone(
    FlightDot dot,
    double ballX,
    double ballY,
    _Beam beam,
    int elapsed,
  ) {
    final double rise = ballY - dot.y;
    if (rise < FlightDotSettings.firstMinimumRisePixels ||
        (dot.x - ballX).abs() >
            FlightDotSettings.firstConeSlope * rise +
                FlightDotSettings.firstConeMargin) {
      return false;
    }
    return _distance(dot.x - beam.lastX, dot.y - beam.lastY) <=
        FlightDotSettings.firstMaximumStepPixels * elapsed;
  }

  /// 예측 위치와의 거리 (문 밖이면 null)
  static double? _gatedDistance(_Beam beam, FlightDot dot, int frameIndex) {
    final GateCircle gate = _gate(beam, frameIndex);
    final double distance = _distance(dot.x - gate.x, dot.y - gate.y);
    return distance > gate.radius ? null : distance;
  }

  /// 시작한 가설의 예측 위치·문 반경. 두 번째 점은 급감속 반영 (예측 0.6배, 창 0.6배)
  static GateCircle _gate(_Beam beam, int frameIndex) {
    final int elapsed = frameIndex - beam.lastFrame;
    final bool isSecondPoint = beam.length == 1;
    final double speedFactor = isSecondPoint
        ? FlightDotSettings.secondPointSpeedFactor
        : 1.0;
    final double gateRatio = isSecondPoint
        ? FlightDotSettings.secondPointGateRatio
        : FlightDotSettings.gateSpeedRatio;
    final double velocityX = beam.velocityX!, velocityY = beam.velocityY!;
    return (
      x: beam.lastX + speedFactor * velocityX * elapsed,
      y: beam.lastY + speedFactor * velocityY * elapsed,
      radius:
          FlightDotSettings.gateBasePixels +
          gateRatio * _distance(velocityX, velocityY) * elapsed +
          FlightDotSettings.gateGrowthPerMiss * beam.misses,
    );
  }

  /// 후보를 이은 가설: 응답(상한) - 거리 벌점 + 첫 검출 상승 속도 가산 - 부호 전환 벌점
  static _Beam _appended(
    _Beam beam,
    int frameIndex,
    FlightDot dot,
    int elapsed,
    double distance,
    double ballY,
  ) {
    double velocityX = (dot.x - beam.lastX) / elapsed;
    double velocityY = (dot.y - beam.lastY) / elapsed;
    if (beam.hasStarted && beam.length >= 2) {
      const double smoothing = FlightDotSettings.velocitySmoothing;
      velocityX = smoothing * beam.velocityX! + (1 - smoothing) * velocityX;
      velocityY = smoothing * beam.velocityY! + (1 - smoothing) * velocityY;
    }
    final int sign = dot.response > 0 ? 1 : -1;
    double gain =
        math.min(dot.response.abs(), FlightDotSettings.responseCap) -
        FlightDotSettings.distancePenalty * distance;
    if (!beam.hasStarted) {
      // 공은 임팩트 지점을 가장 빨리 벗어나는 물체 (흙·디봇 조각보다 빠름)
      gain += math.min(
        FlightDotSettings.firstSpeedBonusRatio * (ballY - dot.y) / elapsed,
        FlightDotSettings.firstSpeedBonusCap,
      );
    }
    if (beam.polarity != 0 && sign != beam.polarity) {
      gain -= FlightDotSettings.polaritySwitchPenalty;
    }
    return _Beam(
      score: beam.score + gain,
      chain: _Chain((frameIndex: frameIndex, dot: dot), beam.chain),
      length: beam.length + 1,
      lastFrame: frameIndex,
      lastX: dot.x,
      lastY: dot.y,
      velocityX: velocityX,
      velocityY: velocityY,
      misses: 0,
      polarity: sign,
    );
  }

  /// 시작 전 가설은 모두 유지 + 같은 (마지막 점, 놓침 수) 중복 제거한 상위 가설 (합쳐서 빔 폭까지)
  static List<_Beam> _prune(List<_Beam> extended, int beamWidth) {
    extended.sort(
      (_Beam first, _Beam second) => second.score.compareTo(first.score),
    );
    final List<_Beam> kept = <_Beam>[
      for (final _Beam beam in extended)
        if (!beam.hasStarted) beam,
    ];
    final Set<(int, double, double, int)> seenKeys = {};
    for (final _Beam beam in extended) {
      final (int, double, double, int) key = (
        beam.lastFrame,
        beam.lastX,
        beam.lastY,
        beam.misses,
      );
      if (!beam.hasStarted || !seenKeys.add(key)) continue;
      kept.add(beam);
      if (kept.length == beamWidth) break;
    }
    return kept;
  }

  /// 사슬(마지막 점 > 부모) > 시간순 점
  static List<LinkedFlightDot> _unwind(_Chain? chain) => <LinkedFlightDot>[
    for (_Chain? link = chain; link != null; link = link.parent) link.point,
  ].reversed.toList();

  static double _distance(double dx, double dy) => math.sqrt(dx * dx + dy * dy);
}
