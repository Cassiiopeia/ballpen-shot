import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 재생 위치 읽기: 큰 시간 숫자(0:12.88)와 그 아래 프레임(386 / 840 · 60fps 단위), 항상 표시
class EditorPlaybackReadout extends StatelessWidget {
  const EditorPlaybackReadout({super.key, required this.playback});

  final EditorPlayback playback;

  static const String _frameLabel = '프레임';
  static const String _frameUnitLabel = '${EditorPlayback.framesPerSecond}fps';

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Duration>(
      valueListenable: playback.position,
      builder: (BuildContext context, Duration position, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              PlaybackTimeFormatter.format(position),
              maxLines: 1,
              style: BsTypography.timecode,
            ),
            const SizedBox(height: BsSpacing.xxs),
            Text(
              '$_frameLabel ${playback.toFrameIndex(position)}'
              ' / ${playback.totalFrameCount} · $_frameUnitLabel',
              maxLines: 1,
              style: BsTypography.caption.copyWith(
                color: BsColors.textSecondary,
                fontFeatures: BsTypography.timecode.fontFeatures,
              ),
            ),
          ],
        );
      },
    );
  }
}
