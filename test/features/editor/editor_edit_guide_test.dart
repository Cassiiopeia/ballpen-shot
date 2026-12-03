import 'package:ballpen_shot/features/editor/presentation/widgets/editor_point_handle_painter.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_guide_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_glow.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'editor_layout_test_harness.dart';
import 'fake_editor_playback.dart';

Finder _findPaintWith<T extends CustomPainter>() {
  return find.byWidgetPredicate(
    (Widget widget) => widget is CustomPaint && widget.painter is T,
  );
}

double _readLayerOpacity(WidgetTester tester, Finder layer) {
  return tester
      .widget<AnimatedOpacity>(
        find.ancestor(of: layer, matching: find.byType(AnimatedOpacity)).first,
      )
      .opacity;
}

void main() {
  testWidgets('정지 상태: 안내선과 고리 손잡이 표시 / 재생 중: 둘 다 숨김', (
    WidgetTester tester,
  ) async {
    final FakeEditorPlayback playback = await pumpEditorLayout(tester);
    await tester.tapAt(findViewportPosition(tester, const Offset(0.2, 0.7)));
    playback.positionNotifier.value = const Duration(seconds: 1);
    // 타구가 선택된 뒤에는 빈 곳 오래 누르기로 점 추가
    await tester.longPressAt(
      findViewportPosition(tester, const Offset(0.5, 0.4)),
    );
    await tester.pumpAndSettle();
    expect(readEditorState(tester).points, hasLength(2));

    final Finder guide = _findPaintWith<EditorTrajectoryGuidePainter>();
    final Finder handles = _findPaintWith<EditorPointHandlePainter>();
    expect(_readLayerOpacity(tester, guide), 1);
    expect(_readLayerOpacity(tester, handles), 1);
    expect(
      guide,
      paints
        ..path(color: BsColors.handleOutline, style: PaintingStyle.stroke)
        ..path(
          color: BsColors.guideLine,
          style: PaintingStyle.stroke,
          strokeWidth: BsSizes.guideLineWidth,
        ),
    );
    // 손잡이: 어두운 외곽선 고리·점 > 밝은 고리(채움 없음) > 작은 가운데 점
    // 선택하지 않은 점(처음 점)은 흐린 고리, 선택한 점(마지막으로 찍은 점)은 더 큰 고리 + 진한 흰색
    expect(readEditorState(tester).selectedPointIndex, 1);
    expect(
      handles,
      paints
        ..circle(color: BsColors.handleOutline, style: PaintingStyle.stroke)
        ..circle(color: BsColors.handleOutline, style: PaintingStyle.fill)
        ..circle(
          color: BsColors.handleRingDim,
          style: PaintingStyle.stroke,
          radius: BsSizes.handleRadius,
        )
        ..circle(
          color: BsColors.handleRingDim,
          radius: BsSizes.handleCenterDotRadius,
        )
        ..circle(
          color: BsGlow.handleColor,
          style: PaintingStyle.stroke,
          radius: BsSizes.selectedHandleRadius,
        )
        ..circle(color: BsColors.handleOutline, style: PaintingStyle.stroke)
        ..circle(color: BsColors.handleOutline, style: PaintingStyle.fill)
        ..circle(
          color: BsColors.accent,
          style: PaintingStyle.stroke,
          radius: BsSizes.selectedHandleRadius,
        )
        ..circle(
          color: BsColors.accent,
          radius: BsSizes.selectedHandleCenterDotRadius,
        ),
    );

    playback.isPlayingNotifier.value = true;
    await tester.pumpAndSettle();
    expect(_readLayerOpacity(tester, guide), 0);
    expect(_readLayerOpacity(tester, handles), 0);
  });

  test('안내선 경로: 곡선·크기가 같으면 같은 Path, 바뀌면 새 Path', () {
    final TrajectoryGuidePathCache pathCache = TrajectoryGuidePathCache();
    final TrajectoryCurve curve = TrajectoryCurve.fromPoints(
      const <TrajectoryPoint>[
        TrajectoryPoint(time: Duration.zero, position: Offset(0.1, 0.8)),
        TrajectoryPoint(time: Duration(seconds: 1), position: Offset(0.6, 0.3)),
      ],
    );
    const Size size = Size(200, 400);
    final Path path = pathCache.resolve(curve, size);
    expect(identical(pathCache.resolve(curve, size), path), isTrue);
    expect(path.getBounds(), const Rect.fromLTRB(20, 120, 120, 320));
    expect(
      identical(pathCache.resolve(curve, const Size(100, 200)), path),
      isFalse,
    );
  });
}
