import 'dart:ui' as ui;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_depth.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// 원근 상시 적용 (#246): 모든 프리셋을 같은 궤적으로 래스터 > 경로 위 두 지점의 선 폭(법선 방향 잉크 화소 수) 비교
const Size _canvasSize = Size(390, 693);
const int _imageWidth = 390;
const int _imageHeight = 693;

// 어두운 회색 배경 (흰 선·검정 그림자 모두 구분)
const int _backgroundLevel = 0x40;
// 잉크 판정: 배경과의 채널 차이 합 하한 (0..765)
const int _inkDifferenceThreshold = 90;

// 폭 측정 지점 (경로 길이 비율): 가까운 쪽(지면 페이드 지난 곳), 먼 쪽(머리 직전)
const double _nearLengthRatio = 0.35;
const double _farLengthRatio = 0.92;
// 먼 쪽 폭 / 가까운 쪽 폭 상한: 원근이 눈에 띄게 적용됨
const double _maximumFarToNearWidthRatio = 0.8;

// 출발 > 정점 > 오른쪽으로 내려오는 궤적 (같은 시간 간격)
const List<Offset> _domePositions = <Offset>[
  Offset(0.20, 0.90),
  Offset(0.30, 0.50),
  Offset(0.45, 0.28),
  Offset(0.60, 0.24),
  Offset(0.74, 0.34),
];

final TrajectoryCurve _domeCurve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
  for (var index = 0; index < _domePositions.length; index++)
    TrajectoryPoint(
      time: Duration(milliseconds: index * 400),
      position: _domePositions[index],
    ),
]);

Future<List<int>> _rasterize(WidgetTester tester, TrajectoryStyle style) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(
      const Color.from(
        alpha: 1,
        red: _backgroundLevel / 255,
        green: _backgroundLevel / 255,
        blue: _backgroundLevel / 255,
      ),
      BlendMode.src,
    );
  TrajectoryPainter(
    curve: _domeCurve,
    style: style,
    readPosition: () => _domeCurve.endTime,
    isFullPathVisible: true,
    repaint: ValueNotifier<int>(0),
  ).paint(canvas, _canvasSize);
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(_imageWidth, _imageHeight);
    final byteData = await image.toByteData();
    image.dispose();
    return byteData!.buffer.asUint8List().toList();
  });
  picture.dispose();
  return bytes!;
}

bool _isInkPixel(List<int> bytes, int x, int y) {
  if (x < 0 || y < 0 || x >= _imageWidth || y >= _imageHeight) return false;
  final offset = (y * _imageWidth + x) * 4;
  var difference = 0;
  for (var channel = 0; channel < 3; channel++) {
    difference += (bytes[offset + channel] - _backgroundLevel).abs();
  }
  return difference > _inkDifferenceThreshold;
}

/// 화면 표본 경로에서 길이 비율 지점의 점과 단위 법선
(Offset, Offset) _pointAndNormalAt(double lengthRatio) {
  final screenSamples = <Offset>[
    for (final sample in _domeCurve.samples)
      Offset(sample.dx * _canvasSize.width, sample.dy * _canvasSize.height),
  ];
  var totalLength = 0.0;
  for (var index = 1; index < screenSamples.length; index++) {
    totalLength += (screenSamples[index] - screenSamples[index - 1]).distance;
  }
  final targetLength = totalLength * lengthRatio;
  var walkedLength = 0.0;
  for (var index = 1; index < screenSamples.length; index++) {
    final step = screenSamples[index] - screenSamples[index - 1];
    if (walkedLength + step.distance >= targetLength) {
      final point =
          screenSamples[index - 1] +
          step * ((targetLength - walkedLength) / step.distance);
      final unit = step / step.distance;
      return (point, Offset(-unit.dy, unit.dx));
    }
    walkedLength += step.distance;
  }
  throw StateError('length ratio out of path');
}

/// 법선 방향으로 양쪽 연속 잉크 화소 수 (0.5px 간격) > 선 폭 (px)
double _measureWidthPixels(List<int> bytes, double lengthRatio) {
  final (center, normal) = _pointAndNormalAt(lengthRatio);
  const stepPixels = 0.5;
  var widthPixels = 0.0;
  for (final side in const <double>[1, -1]) {
    for (var distance = stepPixels; distance < 60; distance += stepPixels) {
      final probe = center + normal * (side * distance);
      if (!_isInkPixel(bytes, probe.dx.round(), probe.dy.round())) break;
      widthPixels += stepPixels;
    }
  }
  return widthPixels;
}

void main() {
  testWidgets('모든 프리셋: 먼 쪽 선 폭이 가까운 쪽보다 눈에 띄게 가늘다 (원근 상시)', (
    WidgetTester tester,
  ) async {
    // tapered(혜성·유성)는 꼬리 쪽 가늘어짐에 원근을 곱함 > 전체 경로로는 비교 불가, 제외
    final perspectivePresets = trajectoryPresets.where(
      (TrajectoryPreset preset) =>
          preset.style.lineEnd != TrajectoryLineEnd.tapered,
    );
    for (final TrajectoryPreset preset in perspectivePresets) {
      final bytes = await _rasterize(tester, preset.style);
      final nearWidth = _measureWidthPixels(bytes, _nearLengthRatio);
      final farWidth = _measureWidthPixels(bytes, _farLengthRatio);
      expect(nearWidth, greaterThan(0), reason: preset.id);
      expect(
        farWidth / nearWidth,
        lessThanOrEqualTo(_maximumFarToNearWidthRatio),
        reason: '${preset.id}: near $nearWidth px, far $farWidth px',
      );
    }
  });

  testWidgets('옛 저장본에서 원근을 끈 스타일(depthLevel off)도 가늘어진다', (
    WidgetTester tester,
  ) async {
    final legacyStyle = TrajectoryStyle.fromJson(<String, Object?>{
      ...trajectoryPresets.first.style.toJson(),
      'depthLevel': 'off',
    });
    final bytes = await _rasterize(tester, legacyStyle);
    final nearWidth = _measureWidthPixels(bytes, _nearLengthRatio);
    final farWidth = _measureWidthPixels(bytes, _farLengthRatio);
    expect(
      farWidth / nearWidth,
      lessThanOrEqualTo(_maximumFarToNearWidthRatio),
    );
  });

  test('원근 척도: 거리 없으면 길이 비율 추정(출발 1, 단조 감소, 하한), 거리 있으면 1/거리 비율', () {
    final estimated = TrajectoryDepth.widthFactorsForSamples(
      cumulativeLengthsPixels: <double>[0, 25, 50, 75, 100],
    );
    expect(estimated.first, 1);
    for (var index = 1; index < estimated.length; index++) {
      expect(estimated[index], lessThan(estimated[index - 1]));
    }
    expect(
      estimated.last,
      greaterThanOrEqualTo(TrajectoryDepth.minimumWidthFactor),
    );

    final fromDistances = TrajectoryDepth.widthFactorsForSamples(
      cumulativeLengthsPixels: <double>[0, 50, 100],
      cameraDistances: <double>[20, 40, 200],
    );
    expect(fromDistances, <double>[1, 0.5, TrajectoryDepth.minimumWidthFactor]);

    // 길이가 다르거나 0 이하 거리는 쓰지 않고 추정으로 대체
    expect(
      TrajectoryDepth.widthFactorsForSamples(
        cumulativeLengthsPixels: <double>[0, 50, 100],
        cameraDistances: <double>[20, 0, 40],
      ),
      TrajectoryDepth.widthFactorsForSamples(
        cumulativeLengthsPixels: <double>[0, 50, 100],
      ),
    );
    // 다가오는 공도 정한 굵기보다 굵어지지 않음
    expect(TrajectoryDepth.widthFactorForDistanceRatio(0.5), 1);
  });
}
