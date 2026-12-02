import 'dart:ui';

import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ProviderContainer container;
  late EditorNotifier notifier;

  EditorState readState() => container.read(editorProvider);

  setUp(() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    // autoDispose 유지용 구독
    container.listen(editorProvider, (_, _) {});
    notifier = container.read(editorProvider.notifier);
  });

  test('처음에는 첫 프리셋이 선택되고 점이 없다', () {
    expect(readState().points, isEmpty);
    expect(readState().selectedPresetId, trajectoryPresets.first.id);
    expect(readState().canUndo, isFalse);
  });

  test('점을 시간순으로 정렬해 추가한다', () {
    notifier.addOrReplacePoint(
      const Duration(milliseconds: 500),
      const Offset(0.5, 0.5),
    );
    notifier.addOrReplacePoint(
      const Duration(milliseconds: 100),
      const Offset(0.1, 0.9),
    );

    expect(readState().points.map((point) => point.time.inMilliseconds), [
      100,
      500,
    ]);
    expect(readState().selectedPointIndex, 0);
    expect(readState().curve.isEmpty, isFalse);
  });

  test('같은 시각에 다시 찍으면 위치만 바꾼다', () {
    notifier.addOrReplacePoint(
      const Duration(milliseconds: 100),
      const Offset(0.1, 0.1),
    );
    notifier.addOrReplacePoint(
      const Duration(milliseconds: 104),
      const Offset(0.4, 0.4),
    );

    expect(readState().points, hasLength(1));
    expect(readState().points.single.position, const Offset(0.4, 0.4));
  });

  test('화면 밖 좌표는 0..1로 가둔다', () {
    notifier.addOrReplacePoint(Duration.zero, const Offset(-0.2, 1.4));
    expect(readState().points.single.position, const Offset(0, 1));
  });

  test('드래그 한 번은 되돌리기 한 번으로 돌아간다', () {
    notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
    notifier.beginPointDrag(0);
    notifier.movePoint(0, const Offset(0.3, 0.3));
    notifier.movePoint(0, const Offset(0.6, 0.6));

    expect(readState().points.single.position, const Offset(0.6, 0.6));
    notifier.undo();
    expect(readState().points.single.position, const Offset(0.2, 0.2));
  });

  test('삭제와 되돌리기, 다시 실행', () {
    notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
    notifier.removePoint(0);
    expect(readState().points, isEmpty);

    notifier.undo();
    expect(readState().points, hasLength(1));
    expect(readState().canRedo, isTrue);

    notifier.redo();
    expect(readState().points, isEmpty);
    expect(readState().canRedo, isFalse);
  });

  test('스타일을 직접 바꾸면 프리셋 선택이 풀리고 되돌리면 복원된다', () {
    notifier.updateStyle((style) => style.copyWith(thickness: 5));
    expect(readState().selectedPresetId, isNull);
    expect(readState().style.thickness, 5);

    notifier.undo();
    expect(readState().selectedPresetId, trajectoryPresets.first.id);
  });

  test('프리셋을 적용하면 스타일이 통째로 바뀐다', () {
    final preset = trajectoryPresets.last;
    notifier.applyPreset(preset);
    expect(readState().style, preset.style);
    expect(readState().selectedPresetId, preset.id);
  });

  test('탭은 처음에 재생, 고르면 바뀌고 같은 탭을 다시 눌러도 유지된다', () {
    expect(readState().selectedTab, EditorTab.playback);
    notifier.selectTab(EditorTab.color);
    expect(readState().selectedTab, EditorTab.color);
    notifier.selectTab(EditorTab.color);
    expect(readState().selectedTab, EditorTab.color);
  });

  test('색을 바꾸면 중계 2색(정점 색)이 해제된다', () {
    notifier.updateStyle(
      (style) => style.copyWith(peakColor: () => const Color(0xffff3b30)),
    );
    expect(readState().style.peakColor, isNotNull);
    notifier.updateStyle(
      (style) => TrajectoryStyleOptions.withColor(
        style,
        BsColors.trajectoryPalette[2],
        BsColors.trajectoryPalette,
      ),
    );
    expect(readState().style.peakColor, isNull);
  });

  test('다른 프리셋을 고르면 정점 색이 남지 않는다', () {
    final TrajectoryPreset duoPreset = trajectoryPresets.firstWhere(
      (preset) => preset.style.peakColor != null,
    );
    notifier.applyPreset(duoPreset);
    expect(readState().style.peakColor, isNotNull);
    notifier.applyPreset(trajectoryPresets.first);
    expect(readState().style.peakColor, isNull);
  });

  test('허용하지 않는 배속은 무시한다', () {
    notifier.setPlaybackSpeed(0.5);
    notifier.setPlaybackSpeed(3);
    expect(readState().playbackSpeed, 0.5);
  });

  test('되돌리기는 최대 단계까지만 보관한다', () {
    for (var count = 0; count < EditorNotifier.maximumUndoDepth + 10; count++) {
      notifier.addOrReplacePoint(
        Duration(milliseconds: count * 100),
        const Offset(0.5, 0.5),
      );
    }
    var undoCount = 0;
    while (readState().canUndo) {
      notifier.undo();
      undoCount++;
    }
    expect(undoCount, EditorNotifier.maximumUndoDepth);
  });
}
