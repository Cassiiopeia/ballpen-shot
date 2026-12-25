import 'dart:math' as math;
import 'dart:ui';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';

/// 착지 뒤 튐 (#241): 착지 > 사용자가 정한 멈춘 자리, 낮아지는 두 번의 튐과 짧은 구름
/// 비행 점과 따로 계산: 착지·거리·자르기·정확도에 영향 없음
abstract final class TrajectoryBounce {
  // 착지 뒤 튐이 다 그려지는 시간 (영상 저장의 움직임 구간도 이만큼 늘어남)
  static const Duration duration = Duration(milliseconds: 600);
  // 켤 때 멈춘 자리: 착지에서 진행 방향으로 (화면 비율)
  static const double _defaultRestDistance = 0.14;
  // 착지 손잡이를 덮지 않는 최소 거리 (화면 비율)
  static const double minimumRestDistance = 0.06;
  // 화면 가장자리 여백 (화면 비율)
  static const double _edgeMargin = 0.03;
  // 첫 튐 높이: 거리 비율과 상한, 둘째 튐은 첫 튐 대비
  static const double _heightPerDistance = 0.35;
  static const double _maximumHeight = 0.035;
  static const double _secondHeightShare = 0.4;
  // 거리 나눔: 첫 튐, 둘째 튐 (나머지는 구름)
  static const double _firstHopShare = 0.6;
  static const double _secondHopShare = 0.3;
  static const int _samplesPerSegment = 16;

  /// 착지와 멈춘 자리 차이 > 튐 선 표본 (착지에서 시작해 멈춘 자리에서 끝남, 저장 좌표)
  static List<Offset> samples(Offset landing, Offset restOffset) {
    final double height = math.min(
      restOffset.distance * _heightPerDistance,
      _maximumHeight,
    );
    Offset at(double share) => landing + restOffset * share;
    const double secondEnd = _firstHopShare + _secondHopShare;
    return <Offset>[
      ..._hop(at(0), at(_firstHopShare), height),
      ..._hop(
        at(_firstHopShare),
        at(secondEnd),
        height * _secondHeightShare,
      ).skip(1),
      at(1),
    ];
  }

  /// 진행률 0..1 만큼 보이는 표본 (끝은 사이를 채움)
  static List<Offset> revealed(List<Offset> samples, double progress) {
    if (progress >= 1 || samples.length < 2) return samples;
    final double position = (samples.length - 1) * math.max(progress, 0);
    final int index = position.floor();
    return <Offset>[
      ...samples.take(index + 1),
      Offset.lerp(samples[index], samples[index + 1], position - index)!,
    ];
  }

  /// 켤 때의 멈춘 자리: 마지막 진행 방향(좌우), 화면을 벗어나면 반대쪽
  static Offset defaultRestOffset(List<TrajectoryPoint> points) {
    final Offset landing = points.last.position;
    final double travel = points.length < 2
        ? 0
        : landing.dx - points[points.length - 2].position.dx;
    final double step = travel < 0
        ? -_defaultRestDistance
        : _defaultRestDistance;
    final bool isInside =
        landing.dx + step >= _edgeMargin &&
        landing.dx + step <= 1 - _edgeMargin;
    return Offset(isInside ? step : -step, 0);
  }

  /// 끈 자리 > 착지에서 최소 거리를 둔 차이
  static Offset clampedRestOffset(Offset restOffset) {
    final double distance = restOffset.distance;
    if (distance >= minimumRestDistance) return restOffset;
    return distance == 0
        ? const Offset(minimumRestDistance, 0)
        : restOffset * (minimumRestDistance / distance);
  }

  /// 두 점 사이의 포물선 한 번 (height: 꼭대기 높이, 위쪽)
  static List<Offset> _hop(Offset start, Offset end, double height) => <Offset>[
    for (int step = 0; step <= _samplesPerSegment; step++)
      Offset.lerp(start, end, step / _samplesPerSegment)! -
          Offset(
            0,
            4 *
                height *
                (step / _samplesPerSegment) *
                (1 - step / _samplesPerSegment),
          ),
  ];
}
