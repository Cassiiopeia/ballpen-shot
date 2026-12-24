import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_course_backdrop.dart';

/// 장면 선은 편집 화면과 같은 TrajectoryPainter 로 그림 (미리 본 모양 = 저장되는 모양)
typedef ProLine = ({TrajectoryCurve curve, TrajectoryStyle style});

// 장면에 맞춘 선 두께 배율 (편집 화면보다 여러 선이 겹침)
const double proLineScale = 0.75;
// 곡선 점의 가로 진행 비율과 높이 비율 (선 미리보기와 같은 모양)
const List<double> _horizontalSteps = <double>[0, 0.28, 0.54, 0.78, 1];
const List<double> _heightSteps = <double>[0, 0.73, 1, 0.82, 0];
const Duration _pointSpan = Duration(milliseconds: 250);

/// 프리셋 id > 장면용 선 모양
TrajectoryStyle proSceneStyle(String presetId) {
  final TrajectoryStyle style = trajectoryPresets
      .firstWhere((TrajectoryPreset preset) => preset.id == presetId)
      .style;
  return style.copyWith(thickness: style.thickness * proLineScale);
}

/// 상자 좌표의 출발점·착지점·정점 높이 > 0~1 좌표 곡선
TrajectoryCurve proArcCurve(
  Size box, {
  required Offset start,
  required Offset end,
  required double apexY,
}) {
  final double rise = (start.dy + end.dy) / 2 - apexY;
  return TrajectoryCurve.fromPoints(<TrajectoryPoint>[
    for (int index = 0; index < _horizontalSteps.length; index++)
      TrajectoryPoint(
        time: _pointSpan * index,
        position: Offset(
          (start.dx + (end.dx - start.dx) * _horizontalSteps[index]) /
              box.width,
          (start.dy +
                  (end.dy - start.dy) * _horizontalSteps[index] -
                  rise * _heightSteps[index]) /
              box.height,
        ),
      ),
  ], isSmoothFollowing: true);
}

/// 코스 위 타구: 착지(상자 폭 비율, 그림 높이 비율)와 정점(상자 높이 비율)
TrajectoryCurve proCourseShot(
  Size box, {
  required double landingX,
  required double landingY,
  required double apexHeight,
}) {
  final Rect scene = BsCourseBackdrop.sceneRectFor(box);
  return proArcCurve(
    box,
    start: BsCourseBackdrop.teeFor(box),
    end: Offset(box.width * landingX, scene.top + scene.height * landingY),
    apexY: box.height * apexHeight,
  );
}

/// 선 하나 그리기 (progress 1: 다 그린 선, 그 전: 날아가는 중)
TrajectoryPainter proLinePainter(ProLine line, {double progress = 1}) =>
    TrajectoryPainter(
      curve: line.curve,
      style: line.style,
      readPosition: () => line.curve.endTime * progress,
      isFullPathVisible: progress >= 1,
      repaint: const AlwaysStoppedAnimation<double>(0),
    );

/// 다 그린 선들을 그림 한 장으로 (매 프레임 번짐 효과를 다시 그리지 않게). opacities 는 lines 와 같은 순서
ui.Image bakeProLines(
  Size box,
  double pixelRatio,
  List<ProLine> lines, {
  List<double>? opacities,
}) {
  return _bakeImage(box, pixelRatio, (Canvas canvas) {
    for (int index = 0; index < lines.length; index++) {
      final double opacity = opacities?[index] ?? 1;
      canvas.saveLayer(
        Offset.zero & box,
        Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
      );
      proLinePainter(lines[index]).paint(canvas, box);
      canvas.restore();
    }
  });
}

/// 구운 그림을 상자에 맞춰 그림
void drawBakedProLines(Canvas canvas, Size box, ui.Image image) {
  canvas.drawImageRect(
    image,
    Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
    Offset.zero & box,
    Paint(),
  );
}

/// 반환 그림의 화소 크기: box(논리 크기) x pixelRatio, 버릴 때 dispose 필요
ui.Image _bakeImage(Size box, double pixelRatio, void Function(Canvas) paint) {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  paint(Canvas(recorder)..scale(pixelRatio));
  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = picture.toImageSync(
    (box.width * pixelRatio).ceil(),
    (box.height * pixelRatio).ceil(),
  );
  picture.dispose();
  return image;
}

/// 다 그린 선 한 개를 칸에 채운 견본 (꼬리·머리 효과가 있는 모양도 선 전체가 보이게)
/// 한 번 구워 두고 그림만 다시 그림 (여러 칸이 매 프레임 번짐 효과를 다시 그리지 않게)
class ProLineSwatch extends StatefulWidget {
  const ProLineSwatch({super.key, required this.style, this.curveFor});

  final TrajectoryStyle style;
  // null: 칸을 가로지르는 기본 포물선
  final TrajectoryCurve Function(Size box)? curveFor;

  @override
  State<ProLineSwatch> createState() => _ProLineSwatchState();
}

class _ProLineSwatchState extends State<ProLineSwatch> {
  ui.Image? _image;
  (Size, double, TrajectoryStyle)? _bakedKey;

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  TrajectoryCurve _defaultCurve(Size box) => proArcCurve(
    box,
    start: Offset(box.width * 0.1, box.height * 0.84),
    end: Offset(box.width * 0.9, box.height * 0.72),
    apexY: box.height * 0.18,
  );

  ui.Image _resolveImage(Size box, double pixelRatio) {
    final (Size, double, TrajectoryStyle) key = (box, pixelRatio, widget.style);
    final ui.Image? cached = _image;
    if (cached != null && key == _bakedKey) return cached;
    cached?.dispose();
    _bakedKey = key;
    return _image = _bakeImage(box, pixelRatio, (Canvas canvas) {
      TrajectoryPainter.thumbnail(
        curve: (widget.curveFor ?? _defaultCurve)(box),
        style: widget.style,
      ).paint(canvas, box);
    });
  }

  @override
  Widget build(BuildContext context) {
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size box = constraints.biggest;
        return CustomPaint(
          size: box,
          painter: _BakedPainter(_resolveImage(box, pixelRatio)),
        );
      },
    );
  }
}

class _BakedPainter extends CustomPainter {
  const _BakedPainter(this.image);

  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) =>
      drawBakedProLines(canvas, size, image);

  @override
  bool shouldRepaint(_BakedPainter oldDelegate) => oldDelegate.image != image;
}
