import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 위 프레임 번호 "48/300": 눌리지 않는 표시 (재생 줄에서 자리를 내줌, #407)
class EditorFrameNumber extends StatelessWidget {
  const EditorFrameNumber({super.key, required this.playback});

  final EditorPlayback playback;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<Duration>(
        valueListenable: playback.position,
        builder: (BuildContext context, Duration position, _) => BsPanel(
          style: BsSurfaceStyle.videoOverlay,
          radius: BsRadius.pill,
          padding: const EdgeInsets.symmetric(
            horizontal: BsSpacing.md,
            vertical: BsSpacing.xs,
          ),
          child: Text(
            '${playback.toFrameIndex(position)}/${playback.totalFrameCount}',
            maxLines: 1,
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ),
      ),
    );
  }
}
