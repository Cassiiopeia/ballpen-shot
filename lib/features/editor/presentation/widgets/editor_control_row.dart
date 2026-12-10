import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_frame_number.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_speed_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_transport_controls.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trim_controls.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 영상 바로 아래 조작 줄: 재생 위치(왼쪽) · 이전 프레임·재생·다음 프레임(가운데) · 속도, 자르기(오른쪽)
class EditorControlRow extends StatelessWidget {
  const EditorControlRow({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
      child: SizedBox(
        height: BsSizes.touchTarget,
        child: Stack(
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: EditorFrameNumber(playback: playback),
            ),
            Center(child: EditorTransportControls(playback: playback)),
            Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const EditorSpeedButton(),
                  EditorTrimToggleButton(playback: playback),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
