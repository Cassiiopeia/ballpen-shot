import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_scrubber.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 재생 줄: 재생·정지, 스크러버(점 눈금, 임팩트 눈금), 이전·다음 프레임
class EditorPlaybackBar extends ConsumerWidget {
  const EditorPlaybackBar({super.key, required this.playback});

  final EditorPlayback playback;

  static const String _playLabel = '재생';
  static const String _pauseLabel = '정지';
  static const String _previousFrameLabel = '이전 프레임';
  static const String _nextFrameLabel = '다음 프레임';
  static const int _previousFrameCount = -1;
  static const int _nextFrameCount = 1;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<TrajectoryPoint> points = ref.watch(
      editorProvider.select((EditorState state) => state.points),
    );
    final List<double> markers = <double>[
      for (final TrajectoryPoint point in points)
        playback.toProgress(point.time),
    ];
    final Duration? impactTime = ref.watch(
      autoTrackProvider.select((AutoTrackState state) => state.impactTime),
    );
    final double? impactMarker = impactTime == null
        ? null
        : playback.toProgress(impactTime);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          _buildPlayPauseButton(),
          const SizedBox(width: BsSpacing.md),
          Expanded(child: _buildScrubber(markers, impactMarker)),
          const SizedBox(width: BsSpacing.sm),
          BsIconButton(
            icon: Icons.chevron_left_rounded,
            semanticLabel: _previousFrameLabel,
            hasGlassBackground: false,
            onPressed: () => playback.stepFrames(_previousFrameCount),
          ),
          BsIconButton(
            icon: Icons.chevron_right_rounded,
            semanticLabel: _nextFrameLabel,
            hasGlassBackground: false,
            onPressed: () => playback.stepFrames(_nextFrameCount),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayPauseButton() {
    return ValueListenableBuilder<bool>(
      valueListenable: playback.isPlaying,
      builder: (BuildContext context, bool isPlaying, _) {
        return BsIconButton(
          icon: isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
          semanticLabel: isPlaying ? _pauseLabel : _playLabel,
          onPressed: playback.togglePlayback,
        );
      },
    );
  }

  /// 재생 시각으로 다시 빌드되는 범위는 스크러버 하나
  Widget _buildScrubber(List<double> markers, double? impactMarker) {
    return ValueListenableBuilder<Duration>(
      valueListenable: playback.position,
      builder: (BuildContext context, Duration position, _) {
        return BsScrubber(
          value: playback.toProgress(position),
          markers: markers,
          emphasisMarker: impactMarker,
          onChanged: playback.seekToProgress,
        );
      },
    );
  }
}
