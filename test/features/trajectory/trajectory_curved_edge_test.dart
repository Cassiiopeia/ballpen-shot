import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

// 곡선 궤적 이음매 검증 (#78), 선 바깥 어두운 띠 없음 검증 (#88): 하늘색 단색 배경 1080x1920 래스터를 행 단위로 스캔
const Size _canvasSize = Size(390, 390 * 1920 / 1080);
const double _pixelRatio = 1080 / 390;
const int _imageWidth = 1080;
const int _imageHeight = 1920;
const int _skyRed = 0xA8;
const int _skyGreen = 0xC4;
const int _skyBlue = 0xE0;

// 배경~본선 색 직선에서 벗어난 거리 상한 (0..255 채널 기준): 검정 테두리가 섞이면 이 값을 크게 넘음
const double _maximumColorResidual = 10;
// 인접 행 본선 폭 변화 상한 (px): 꺾이는 구간에서 굵기가 튀지 않음
const double _maximumRowWidthStepPixels = 2;
// 폭 비교 대상 행: 행당 중심 이동 상한 (px, 이보다 완만하면 가로 run 왜곡)
const double _maximumCenterShiftPixels = 1.5;
// 행 스캔 범위: 지면 페이드로 본선이 옅어지는 아래쪽 제외, 정점·끝 캡 부근(위쪽 30행)은 가로 단면이 왜곡되어 폭 비교만 제외
const int _lastScannedRow = 1250;
const int _minimumRunPixels = 8;
const int _apexExcludedRows = 30;
// 기울기 계산에 쓰는 앞뒤 행 간격
const int _slopeWindowRows = 4;

// 정점에서 둥글게 꺾여 내려오는 궤적, 좌우로 휜 궤적, 거의 수직으로 솟는 궤적 (원근 굵기 계단 #170)
const Map<String, List<Offset>> _curvedShots = <String, List<Offset>>{
  'steepRise': <Offset>[
    Offset(0.56, 0.92),
    Offset(0.54, 0.62),
    Offset(0.52, 0.42),
    Offset(0.51, 0.30),
    Offset(0.505, 0.24),
  ],
  'dome': <Offset>[
    Offset(0.30, 0.92),
    Offset(0.36, 0.55),
    Offset(0.45, 0.30),
    Offset(0.55, 0.22),
    Offset(0.65, 0.30),
    Offset(0.72, 0.50),
  ],
  'leftBend': <Offset>[
    Offset(0.55, 0.92),
    Offset(0.50, 0.62),
    Offset(0.38, 0.42),
    Offset(0.24, 0.32),
    Offset(0.12, 0.30),
  ],
  'rightBend': <Offset>[
    Offset(0.40, 0.92),
    Offset(0.46, 0.64),
    Offset(0.60, 0.44),
    Offset(0.76, 0.33),
    Offset(0.86, 0.34),
  ],
};

Future<List<int>> _rasterize(
  WidgetTester tester,
  List<Offset> positions, {
  TrajectoryStyle? style,
  Duration? time,
}) async {
  final curve = TrajectoryCurve.fromPoints(<TrajectoryPoint>[
    for (var index = 0; index < positions.length; index++)
      TrajectoryPoint(
        time: Duration(milliseconds: index * 450),
        position: positions[index],
      ),
  ]);
  final inkStyle =
      style ??
      trajectoryPresets
          .firstWhere((TrajectoryPreset preset) => preset.id == 'tour')
          .style;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(
      const Color.from(
        alpha: 1,
        red: _skyRed / 255,
        green: _skyGreen / 255,
        blue: _skyBlue / 255,
      ),
      BlendMode.src,
    )
    ..scale(_pixelRatio);
  TrajectoryPainter(
    curve: curve,
    style: inkStyle,
    readPosition: () => time ?? curve.endTime,
    isFullPathVisible: false,
    // 착지 자리 흰 원(어두운 외곽선)은 선 색 검사 대상 아님
    isLandingEnd: false,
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

// 픽셀 색이 배경 > 본선 색 직선(안티앨리어싱·페이드 혼합색이 놓이는 선)에서 벗어난 거리
double _residualFromSkyInkLine(
  List<int> bytes,
  int offset,
  List<double> skyChannels,
  List<double> inkChannels,
) {
  var directionLengthSquared = 0.0;
  var projection = 0.0;
  for (var channel = 0; channel < 3; channel++) {
    final direction = inkChannels[channel] - skyChannels[channel];
    directionLengthSquared += direction * direction;
    projection += (bytes[offset + channel] - skyChannels[channel]) * direction;
  }
  final mixRatio = (projection / directionLengthSquared).clamp(0.0, 1.0);
  var residualSquared = 0.0;
  for (var channel = 0; channel < 3; channel++) {
    final expected =
        skyChannels[channel] +
        mixRatio * (inkChannels[channel] - skyChannels[channel]);
    final difference = bytes[offset + channel] - expected;
    residualSquared += difference * difference;
  }
  return math.sqrt(residualSquared);
}

// 본선(붉은 잉크) 판정: 하늘색과 달리 R이 G보다 크게 높음
bool _isCorePixel(List<int> bytes, int offset) =>
    bytes[offset] - bytes[offset + 1] > 90 && bytes[offset] > 150;

void main() {
  testWidgets('선 굵기·색 픽셀 측정: 곡선별 행 폭, 어두운 띠 없음, 옛 hasEdge 저장본', (
    WidgetTester tester,
  ) async {
    await runRows(<String, FutureOr<void> Function()>{
      for (final MapEntry<String, List<Offset>> entry
          in _curvedShots.entries) ...<String, FutureOr<void> Function()>{
        '곡선 ${entry.key}: 선 바깥에 어두운 띠가 없음 (모든 픽셀이 배경과 본선 사이 색)': () async {
          final bytes = await _rasterize(tester, entry.value);
          final inkColor = trajectoryPresets
              .firstWhere((TrajectoryPreset preset) => preset.id == 'tour')
              .style
              .color;
          final skyChannels = <double>[
            _skyRed.toDouble(),
            _skyGreen.toDouble(),
            _skyBlue.toDouble(),
          ];
          final inkChannels = <double>[
            inkColor.r * 255,
            inkColor.g * 255,
            inkColor.b * 255,
          ];
          var maximumResidual = 0.0;
          var inkPixelCount = 0;
          for (var offset = 0; offset < bytes.length; offset += 4) {
            final residual = _residualFromSkyInkLine(
              bytes,
              offset,
              skyChannels,
              inkChannels,
            );
            maximumResidual = math.max(maximumResidual, residual);
            if (_isCorePixel(bytes, offset)) {
              inkPixelCount++;
            }
          }
          expect(inkPixelCount, greaterThan(1000));
          expect(maximumResidual, lessThanOrEqualTo(_maximumColorResidual));
        },
        '곡선 ${entry.key}: 본선이 한 색이고 행마다 굵기가 튀지 않음': () async {
          final bytes = await _rasterize(tester, entry.value);
          final rowRuns = <int, (int, double)>{};
          var scannedRowCount = 0;
          for (var row = 0; row < _imageHeight; row++) {
            final runPixelOffsets = <int>[];
            for (var column = 0; column < _imageWidth; column++) {
              final offset = (row * _imageWidth + column) * 4;
              if (_isCorePixel(bytes, offset)) {
                runPixelOffsets.add(offset);
              }
            }
            // 정점 가로 구간·교차 구간은 한 덩어리 run이 아니거나 넓으므로 건너뜀
            final isSingleRun =
                runPixelOffsets.isNotEmpty &&
                (runPixelOffsets.last - runPixelOffsets.first) ~/ 4 + 1 ==
                    runPixelOffsets.length;
            if (!isSingleRun ||
                runPixelOffsets.length > 60 ||
                runPixelOffsets.length < _minimumRunPixels ||
                row > _lastScannedRow) {
              continue;
            }
            scannedRowCount++;
            // 본선 안쪽 픽셀 색 일정 (구슬 이음매 없음): 양 끝 3px 제외
            final interiorOffsets = runPixelOffsets.sublist(
              3,
              math.max(3, runPixelOffsets.length - 3),
            );
            for (final offset in interiorOffsets) {
              expect(
                (bytes[offset] - bytes[interiorOffsets.first]).abs(),
                lessThanOrEqualTo(6),
                reason: '${entry.key} row $row seam',
              );
            }
            rowRuns[row] = (
              runPixelOffsets.length,
              ((runPixelOffsets.first + runPixelOffsets.last) / 2) /
                  4 %
                  _imageWidth,
            );
          }
          // 수직 단면 폭 = 행 폭 x cos(기울기, 4행 구간), 가파른 구간만 이웃 행과 비교
          double? previousPerpendicularWidth;
          final scannedRows = rowRuns.keys.toList()..sort();
          for (final row in scannedRows) {
            if (row < scannedRows.first + _apexExcludedRows) {
              previousPerpendicularWidth = null;
              continue;
            }
            final before = rowRuns[row - _slopeWindowRows];
            final after = rowRuns[row + _slopeWindowRows];
            if (before == null || after == null) {
              previousPerpendicularWidth = null;
              continue;
            }
            final centerShift = (after.$2 - before.$2) / (2 * _slopeWindowRows);
            if (centerShift.abs() > _maximumCenterShiftPixels) {
              previousPerpendicularWidth = null;
              continue;
            }
            final perpendicularWidth =
                rowRuns[row]!.$1 / math.sqrt(1 + centerShift * centerShift);
            if (previousPerpendicularWidth != null) {
              expect(
                (perpendicularWidth - previousPerpendicularWidth).abs(),
                lessThanOrEqualTo(_maximumRowWidthStepPixels),
                reason: '${entry.key} row $row width jump',
              );
            }
            previousPerpendicularWidth = perpendicularWidth;
          }
          expect(scannedRowCount, greaterThan(300));
        },
      },
      '타구 직후 3프레임(100ms): 지면 페이드에 가려지지 않고 본선이 보임 (#413)': () async {
        final bytes = await _rasterize(
          tester,
          _curvedShots['steepRise']!,
          time: const Duration(milliseconds: 100),
        );
        var inkPixelCount = 0;
        for (var offset = 0; offset < bytes.length; offset += 4) {
          if (_isCorePixel(bytes, offset)) {
            inkPixelCount++;
          }
        }
        expect(inkPixelCount, greaterThan(300));
      },
      '옛 저장본(hasEdge true): 읽어도 테두리 없이 hasEdge false와 같은 그림': () async {
        final tourStyle = trajectoryPresets
            .firstWhere((TrajectoryPreset preset) => preset.id == 'tour')
            .style;
        final legacyStyle = TrajectoryStyle.fromJson(
          tourStyle.copyWith(hasEdge: true).toJson(),
        );
        expect(legacyStyle.hasEdge, isTrue);
        final positions = _curvedShots['dome']!;
        final legacyBytes = await _rasterize(
          tester,
          positions,
          style: legacyStyle,
        );
        final plainBytes = await _rasterize(tester, positions);
        expect(legacyBytes, plainBytes);
      },
    });
  });
}
