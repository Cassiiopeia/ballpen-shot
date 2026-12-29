import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';

/// 첫 실행 영상의 선: 프레임마다 그 카메라에 비친 공의 길 (tool/intro_drive_scene.py 가 만듦)
/// 좌표는 영상 칸 비율
class IntroDrivePath {
  IntroDrivePath._(Map<String, Object?> data)
    : _framesPerSecond = data['framesPerSecond']! as int,
      _firstLineFrame = data['firstLineFrame']! as int,
      _landingFrame = data['landingFrame']! as int,
      _flownShares = _toNumbers(data['flownShares']),
      _ballRadii = _toNumbers(data['ballRadii']),
      _movingPaths = <List<Offset>>[
        for (final Object? path in data['movingPaths']! as List<Object?>)
          _toPoints(path),
      ],
      settledCurve = _toCurve(_toPoints(data['settledPath']), 1),
      _settledPoints = _toPoints(data['settledPath']);

  static const String _assetPath = 'assets/illustrations/intro_drive_path.json';
  // 착지 뒤 공 점이 남는 시간 (프레임)
  static const int _ballHoldFrames = 18;

  final int _framesPerSecond;
  final int _firstLineFrame;
  final int _landingFrame;
  final List<double> _flownShares;
  final List<double> _ballRadii;
  // 카메라가 움직이는 동안의 프레임별 길
  final List<List<Offset>> _movingPaths;
  final List<Offset> _settledPoints;
  // 착지까지의 전체 선 (마지막 카메라)
  final TrajectoryCurve settledCurve;

  static Future<IntroDrivePath> load() async => IntroDrivePath._(
    jsonDecode(await rootBundle.loadString(_assetPath)) as Map<String, Object?>,
  );

  /// 재생 시각 > 그 순간까지의 선, 공 자리와 반지름(폭 비율), 착지 여부. 타격 전이면 null
  ({TrajectoryCurve curve, Offset? ball, double ballRadius, bool isLanded})? at(
    Duration position,
  ) {
    final int frame =
        position.inMicroseconds *
        _framesPerSecond ~/
        Duration.microsecondsPerSecond;
    final int index = frame - _firstLineFrame;
    if (index < 0) return null;
    final int clamped = index.clamp(0, _flownShares.length - 1);
    final double share = _flownShares[clamped];
    final bool isLanded = frame >= _landingFrame;
    final List<Offset> points = index < _movingPaths.length
        ? _movingPaths[index]
        : _toFlownPoints(share);
    return (
      curve: isLanded && index >= _movingPaths.length
          ? settledCurve
          : _toCurve(points, share),
      ball: frame > _landingFrame + _ballHoldFrames ? null : points.last,
      ballRadius: _ballRadii[clamped],
      isLanded: isLanded,
    );
  }

  /// 마지막 카메라의 길에서 날아간 만큼 (앞머리는 사이 점)
  List<Offset> _toFlownPoints(double share) {
    final double last = share * (_settledPoints.length - 1);
    final int whole = last.floor().clamp(0, _settledPoints.length - 2);
    return <Offset>[
      ..._settledPoints.take(whole + 1),
      Offset.lerp(
        _settledPoints[whole],
        _settledPoints[whole + 1],
        (last - whole).clamp(0, 1),
      )!,
    ];
  }

  /// 비행 시간에 고른 점 > 선 (share: 전체 비행 중 날아간 몫)
  static TrajectoryCurve _toCurve(List<Offset> points, double share) =>
      TrajectoryCurve.fromPoints(<TrajectoryPoint>[
        for (int index = 0; index < points.length; index++)
          TrajectoryPoint(
            time:
                TrajectoryPainter.previewFlightDuration *
                (share * index / (points.length - 1)),
            position: points[index],
          ),
      ], isSmoothFollowing: true);

  static List<double> _toNumbers(Object? values) => <double>[
    for (final Object? value in values! as List<Object?>)
      (value! as num).toDouble(),
  ];

  static List<Offset> _toPoints(Object? values) {
    final List<double> numbers = _toNumbers(values);
    return <Offset>[
      for (int index = 0; index + 1 < numbers.length; index += 2)
        Offset(numbers[index], numbers[index + 1]),
    ];
  }
}
