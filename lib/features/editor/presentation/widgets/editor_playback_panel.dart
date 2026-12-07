import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_speed_control.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_view_toggle_chips.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 탭 한 줄: 속도(0.25x·0.5x·1x) + 보기 칩(좌우 반전·전체 궤적), 폭이 모자라면 칩만 아래 줄로
/// 타구 이동·타구 동작은 영상 아래 타구 줄이 모든 탭에서 맡음
class EditorPlaybackPanel extends StatelessWidget {
  const EditorPlaybackPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final double chipsMinimumWidth = EditorViewToggleChips.measureMinimumWidth(
      MediaQuery.textScalerOf(context),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.md,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double spareWidth =
              constraints.maxWidth -
              BsSizes.speedControlWidth -
              BsSpacing.sm -
              chipsMinimumWidth;
          if (spareWidth < 0) {
            return const Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                EditorPlaybackSpeedControl(),
                EditorViewToggleChips(),
              ],
            );
          }
          // 남는 폭은 속도와 칩이 반씩
          return Row(
            children: <Widget>[
              SizedBox(
                width: BsSizes.speedControlWidth + spareWidth / 2,
                child: const EditorPlaybackSpeedControl(),
              ),
              const SizedBox(width: BsSpacing.sm),
              const Expanded(child: EditorViewToggleChips()),
            ],
          );
        },
      ),
    );
  }
}
