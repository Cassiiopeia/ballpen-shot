import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/presentation/design/components/bs_hold_repeat_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 아래 가운데 재생 조작 알약: 이전 프레임, 재생·정지, 다음 프레임 (#414)
/// 프레임 버튼은 길게 누르면 연속 이동
class EditorTransportControls extends StatelessWidget {
  const EditorTransportControls({super.key, required this.playback});

  final EditorPlayback playback;

  // 버튼 3개(이전 프레임, 재생, 다음 프레임) 폭: 조작 줄이 양옆 자리를 계산할 때 씀
  static const double width = BsSizes.touchTarget * 3;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return BsPanel(
      style: BsSurfaceStyle.videoOverlay,
      radius: BsRadius.pill,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          BsHoldRepeatIconButton(
            icon: Icons.chevron_left_rounded,
            semanticLabel: texts.editorPreviousFrame,
            onStep: () => playback.stepFrames(-1),
          ),
          _buildPlayButton(),
          BsHoldRepeatIconButton(
            icon: Icons.chevron_right_rounded,
            semanticLabel: texts.editorNextFrame,
            onStep: () => playback.stepFrames(1),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayButton() {
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        return BsIconButton(
          icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          semanticLabel: isPlaying
              ? AppLocalizations.of(context).editorPause
              : AppLocalizations.of(context).editorPlay,
          hasBackground: false,
          onPressed: playback.togglePlayback,
        );
      },
    );
  }
}
