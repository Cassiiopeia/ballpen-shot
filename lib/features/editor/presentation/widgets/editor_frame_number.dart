import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 위 재생 위치 "1.60 / 10.0초": 눌리지 않는 표시 (재생 줄에서 자리를 내줌, #407)
class EditorFrameNumber extends StatelessWidget {
  const EditorFrameNumber({super.key, required this.playback});

  final EditorPlayback playback;

  static double _toSeconds(Duration time) =>
      time.inMicroseconds / Duration.microsecondsPerSecond;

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
            '${_toSeconds(position).toStringAsFixed(2)} / '
            '${_toSeconds(playback.videoDuration).toStringAsFixed(1)}초',
            maxLines: 1,
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ),
      ),
    );
  }
}
