import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_state.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_row.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_toggle_option_tile.dart';
import 'package:ballpen_shot/presentation/design/components/bs_option_tile.dart';

/// 비디오 패널: 재생 속도(순환), 좌우 반전, 전체 궤적(켬·끔), 궤적 추가, 궤적 삭제, 다시 분석
/// 궤적 삭제는 선택한 타구가 있을 때, 다시 분석은 자동 감지가 가능할 때만 표시
class VideoOptionPanel extends ConsumerWidget {
  const VideoOptionPanel({super.key});

  static const String _speedLabel = '속도';
  static const String _mirrorLabel = '좌우 반전';
  static const String _fullPathLabel = '전체 궤적';
  static const String _addFlightLabel = '궤적 추가';
  static const String _removeFlightLabel = '궤적 삭제';
  static const String _reanalyzeLabel = '자동 분석';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (
      bool isMirrored,
      bool isFullPathVisible,
      bool hasSelectedFlight,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) => (
          state.isMirrored,
          state.isFullPathVisible,
          state.selectedFlight != null,
        ),
      ),
    );
    final EditorNotifier editorNotifier = ref.read(editorProvider.notifier);
    final bool canAnalyze = ref.watch(
      autoTrackProvider.select((AutoTrackState state) => state.canAnalyze),
    );
    return EditorOptionRow(
      isScrollable: true,
      peekingChildCount: EditorOptionRow.scrollablePeekingChildCount,
      children: <Widget>[
        const _PlaybackSpeedTile(),
        EditorToggleOptionTile(
          label: _mirrorLabel,
          icon: Icons.flip_rounded,
          isEnabled: isMirrored,
          onPressed: editorNotifier.toggleMirror,
        ),
        EditorToggleOptionTile(
          label: _fullPathLabel,
          icon: Icons.route_rounded,
          isEnabled: isFullPathVisible,
          onPressed: editorNotifier.toggleFullPath,
        ),
        BsOptionTile(
          label: _addFlightLabel,
          icon: Icons.add_rounded,
          isSelected: false,
          onPressed: editorNotifier.addEmptyFlight,
        ),
        if (hasSelectedFlight)
          BsOptionTile(
            label: _removeFlightLabel,
            icon: Icons.delete_outline_rounded,
            isSelected: false,
            onPressed: editorNotifier.removeSelectedFlight,
          ),
        if (canAnalyze) const _ReanalyzeTile(),
      ],
    );
  }
}

/// 재생 속도 타일: 누를 때마다 다음 속도로 순환
class _PlaybackSpeedTile extends ConsumerWidget {
  const _PlaybackSpeedTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final double playbackSpeed = ref.watch(
      editorProvider.select((EditorState state) => state.playbackSpeed),
    );
    return BsOptionTile(
      label: VideoOptionPanel._speedLabel,
      valueLabel: TrajectoryStyleOptions.toPlaybackSpeedLabel(playbackSpeed),
      icon: Icons.speed_rounded,
      isSelected: false,
      onPressed: () => ref
          .read(editorProvider.notifier)
          .setPlaybackSpeed(
            TrajectoryStyleOptions.nextPlaybackSpeed(
              playbackSpeed,
              EditorNotifier.playbackSpeeds,
            ),
          ),
    );
  }
}

/// 다시 분석 타일: 분석 중에는 선택 표시만 (표시 여부는 패널이 canAnalyze로 정함)
class _ReanalyzeTile extends ConsumerWidget {
  const _ReanalyzeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isAnalyzing = ref.watch(
      autoTrackProvider.select(
        (AutoTrackState state) => state.status == AutoTrackStatus.analyzing,
      ),
    );
    return BsOptionTile(
      label: VideoOptionPanel._reanalyzeLabel,
      icon: Icons.auto_awesome_rounded,
      isSelected: isAnalyzing,
      onPressed: () {
        if (!isAnalyzing) ref.read(autoTrackProvider.notifier).restart();
      },
    );
  }
}
