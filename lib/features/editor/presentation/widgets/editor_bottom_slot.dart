import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_sheet_coverage_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_bottom_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 편집 화면 아래 자리: 평소에는 아래 판, 입력 시트가 가리는 동안에는 가린 높이만큼 비워 영상을 위로
/// 아래 판은 내려가며 사라지고 숨겨 둔 채 유지 (시트를 연 줄의 상태 보존)
class EditorBottomSlot extends ConsumerWidget {
  const EditorBottomSlot({
    super.key,
    required this.playback,
    required this.canSaveDefaultStyle,
  });

  final EditorPlayback playback;
  // false: 저장 불가 (웹) > 기본값 버튼 숨김
  final bool canSaveDefaultStyle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final double coveredHeight = ref.watch(editorSheetCoverageProvider);
    final Duration duration = BsMotion.resolve(context, BsMotion.sheetEnter);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AnimatedContainer(
          duration: duration,
          curve: BsMotion.curve,
          height: coveredHeight,
        ),
        // 0 다 보임, 1 다 숨음
        TweenAnimationBuilder<double>(
          tween: Tween<double>(end: coveredHeight > 0 ? 1 : 0),
          duration: duration,
          curve: BsMotion.curve,
          child: EditorBottomPanel(
            playback: playback,
            canSaveDefaultStyle: canSaveDefaultStyle,
          ),
          builder: (BuildContext context, double hiddenAmount, Widget? panel) =>
              Offstage(
                offstage: hiddenAmount >= 1,
                child: ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: 1 - hiddenAmount,
                    child: panel,
                  ),
                ),
              ),
        ),
      ],
    );
  }
}
