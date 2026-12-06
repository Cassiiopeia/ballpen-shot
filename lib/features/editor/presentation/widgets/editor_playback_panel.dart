import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_context_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_speed_control.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_view_option_pair.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 탭: 속도 > 보기 옵션(좌우 반전·전체 궤적) > 상황별 한 줄 (시간·스크러버·타구 이동·프레임 이동은 영상 아래 타임라인이 모든 탭에서 맡음)
class EditorPlaybackPanel extends StatelessWidget {
  const EditorPlaybackPanel({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: BsSpacing.md),
      child: Column(
        children: <Widget>[
          // 속도·보기 옵션 (글자가 커져 높이를 넘으면 스크롤, 상황별 한 줄은 바닥 고정)
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: BsSpacing.screenEdge,
              ),
              child: Column(
                children: <Widget>[
                  EditorPlaybackSpeedControl(),
                  const SizedBox(height: BsSpacing.sm),
                  const EditorViewOptionPair(),
                ],
              ),
            ),
          ),
          EditorContextRow(playback: playback),
        ],
      ),
    );
  }
}
