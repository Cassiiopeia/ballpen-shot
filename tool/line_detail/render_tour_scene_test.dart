import 'dart:io';
import 'dart:ui' as ui;

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// 중계 영상 구도 합성 장면 (#59): 1080x1920, 뒤에서 찍은 수직에 가까운 궤적 누적
// 실행: flutter test tool/line_detail/render_tour_scene_test.dart
//        --dart-define=OUTPUT_DIR=<폴더> [--dart-define=PRESET_ID=tour]
const String _outputDirectoryPath = String.fromEnvironment(
  'OUTPUT_DIR',
  defaultValue: 'docs/projectops/launch/line_detail',
);
const String _presetId = String.fromEnvironment(
  'PRESET_ID',
  defaultValue: 'tour',
);

// 논리 크기(휴대폰 폭 390) x 배율 = 1080x1920
const Size _canvasSize = Size(390, 390 * 1920 / 1080);
const double _pixelRatio = 1080 / 390;

// 하늘·잔디 배경 색, 지평선 높이 (캔버스 높이 대비)
const Color _skyTop = Color(0xFF8FB4D8);
const Color _skyHorizon = Color(0xFFD9E3EC);
const Color _grassFar = Color(0xFF6E8F3E);
const Color _grassNear = Color(0xFF55772E);
const double _horizonRatio = 0.58;

// 샷별 점 (시각 ms, 정규화 좌표): 첫 샷은 참고 영상 구도 (출발 x 0.45 > 정점 x 0.34)
const List<List<(int, Offset)>> _shots = <List<(int, Offset)>>[
  <(int, Offset)>[
    (0, Offset(0.45, 0.92)),
    (300, Offset(0.445, 0.6)),
    (800, Offset(0.43, 0.36)),
    (1500, Offset(0.39, 0.235)),
    (2200, Offset(0.34, 0.2)),
  ],
  <(int, Offset)>[
    (0, Offset(0.47, 0.92)),
    (300, Offset(0.48, 0.62)),
    (800, Offset(0.5, 0.4)),
    (1500, Offset(0.54, 0.29)),
    (2200, Offset(0.585, 0.27)),
  ],
  <(int, Offset)>[
    (0, Offset(0.46, 0.92)),
    (300, Offset(0.455, 0.64)),
    (800, Offset(0.45, 0.44)),
    (1500, Offset(0.44, 0.34)),
    (2200, Offset(0.425, 0.31)),
  ],
];

// 곡선 장면 (#78): 정점에서 둥글게 꺾여 내려오는 궤적, 좌우로 휜 궤적
const List<List<(int, Offset)>> _curvedShots = <List<(int, Offset)>>[
  // 돔형: 오른쪽 위로 올라 정점에서 둥글게 꺾여 내려옴
  <(int, Offset)>[
    (0, Offset(0.30, 0.92)),
    (400, Offset(0.36, 0.55)),
    (900, Offset(0.45, 0.30)),
    (1400, Offset(0.55, 0.22)),
    (1900, Offset(0.65, 0.30)),
    (2400, Offset(0.72, 0.50)),
  ],
  // 왼쪽으로 크게 휜 궤적 (S자 없이 한 방향)
  <(int, Offset)>[
    (0, Offset(0.55, 0.92)),
    (300, Offset(0.50, 0.62)),
    (800, Offset(0.38, 0.42)),
    (1500, Offset(0.24, 0.32)),
    (2200, Offset(0.12, 0.30)),
  ],
  // 오른쪽으로 휘었다가 정점에서 되돌아오는 궤적
  <(int, Offset)>[
    (0, Offset(0.40, 0.92)),
    (300, Offset(0.46, 0.64)),
    (800, Offset(0.60, 0.44)),
    (1500, Offset(0.76, 0.33)),
    (2200, Offset(0.86, 0.34)),
  ],
];

// 포물선 장면 (#82): 수직에 가깝게 올라 정점에서 내려오는 궤적, 좌우로 휘며 내려오는 궤적
const List<List<(int, Offset)>> _apexShots = <List<(int, Offset)>>[
  <(int, Offset)>[
    (0, Offset(0.40, 0.90)),
    (400, Offset(0.43, 0.55)),
    (900, Offset(0.46, 0.28)),
    (1400, Offset(0.49, 0.18)),
    (1900, Offset(0.52, 0.26)),
    (2400, Offset(0.55, 0.52)),
    (2800, Offset(0.57, 0.80)),
  ],
  <(int, Offset)>[
    (0, Offset(0.62, 0.90)),
    (400, Offset(0.55, 0.56)),
    (900, Offset(0.44, 0.32)),
    (1400, Offset(0.33, 0.22)),
    (1900, Offset(0.22, 0.30)),
    (2400, Offset(0.14, 0.52)),
    (2800, Offset(0.08, 0.78)),
  ],
];

TrajectoryCurve _toCurve(List<(int, Offset)> shotPoints) =>
    TrajectoryCurve.fromPoints(<TrajectoryPoint>[
      for (final (int milliseconds, Offset position) in shotPoints)
        TrajectoryPoint(
          time: Duration(milliseconds: milliseconds),
          position: position,
        ),
    ]);

void _paintBackground(Canvas canvas) {
  final horizonY = _canvasSize.height * _horizonRatio;
  final skyRect = Rect.fromLTWH(0, 0, _canvasSize.width, horizonY);
  final grassRect = Rect.fromLTRB(
    0,
    horizonY,
    _canvasSize.width,
    _canvasSize.height,
  );
  canvas
    ..drawRect(
      skyRect,
      Paint()
        ..shader = ui.Gradient.linear(
          skyRect.topCenter,
          skyRect.bottomCenter,
          <Color>[_skyTop, _skyHorizon],
        ),
    )
    ..drawRect(
      grassRect,
      Paint()
        ..shader = ui.Gradient.linear(
          grassRect.topCenter,
          grassRect.bottomCenter,
          <Color>[_grassFar, _grassNear],
        ),
    );
}

/// 장면 1장 저장: 배경 > 샷들 (모두 착지 후 시각)
Future<void> _renderScene(
  WidgetTester tester,
  String fileName,
  List<List<(int, Offset)>> shots,
) async {
  final style = trajectoryPresets
      .firstWhere((TrajectoryPreset preset) => preset.id == _presetId)
      .style;
  final repaint = ValueNotifier<int>(0);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(_pixelRatio);
  _paintBackground(canvas);
  for (final shotPoints in shots) {
    final curve = _toCurve(shotPoints);
    TrajectoryPainter(
      curve: curve,
      style: style,
      readPosition: () => curve.endTime,
      isFullPathVisible: false,
      repaint: repaint,
    ).paint(canvas, _canvasSize);
  }
  final picture = recorder.endRecording();
  await tester.runAsync(() async {
    final image = await picture.toImage(1080, 1920);
    final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File(
      '$_outputDirectoryPath/$fileName',
    ).writeAsBytesSync(pngBytes!.buffer.asUint8List());
    image.dispose();
  });
  picture.dispose();
}

void main() {
  testWidgets('합성 장면: 샷 1개(측정용), 샷 3개 누적을 PNG로 저장', (tester) async {
    Directory(_outputDirectoryPath).createSync(recursive: true);
    await _renderScene(
      tester,
      '${_presetId}_single.png',
      _shots.take(1).toList(),
    );
    await _renderScene(tester, '${_presetId}_stacked.png', _shots);
    // 곡선 장면: 궤적별 단독(측정용) + 3개 누적
    for (var index = 0; index < _curvedShots.length; index++) {
      await _renderScene(
        tester,
        '${_presetId}_curved_$index.png',
        <List<(int, Offset)>>[_curvedShots[index]],
      );
    }
    await _renderScene(tester, '${_presetId}_curved_stacked.png', _curvedShots);
    // 포물선 장면 (#82): 궤적별 단독(측정용)
    for (var index = 0; index < _apexShots.length; index++) {
      await _renderScene(
        tester,
        '${_presetId}_apex_$index.png',
        <List<(int, Offset)>>[_apexShots[index]],
      );
    }
  });
}
