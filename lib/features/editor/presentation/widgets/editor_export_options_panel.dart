import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 영상 저장 옵션 선택: 해상도, 궤적 포함, 궤적 표시 방식, 배속, 저장 후 동작을 칩 줄로 고름
/// 편집 화면에서 열면 좌우 반전 줄 추가 (편집 내용에 속해 저장된 샷 목록에서는 없음)
/// 궤적을 빼면 궤적 표시 방식 줄은 숨김 (고를 의미가 없음)
class EditorExportOptionsPanel extends ConsumerWidget {
  const EditorExportOptionsPanel({super.key, this.canChooseMirror = false});

  final bool canChooseMirror;

  static const String resolutionTitle = '해상도';
  static const String trajectoryTitle = '궤적';
  static const String displayTitle = '궤적 표시';
  static const String speedTitle = '배속';
  static const String afterActionTitle = '저장 후';
  static const String mirrorTitle = '좌우 반전';

  static const Map<ExportResolution, String> resolutionLabels =
      <ExportResolution, String>{
        ExportResolution.original: '원본',
        ExportResolution.p1080: '1080p',
        ExportResolution.p720: '720p',
      };
  static const String trajectoryIncludedLabel = '궤적 입힌 영상';
  static const String trajectoryExcludedLabel = '원본 영상';
  static const Map<ExportTrajectoryDisplay, String> displayLabels =
      <ExportTrajectoryDisplay, String>{
        ExportTrajectoryDisplay.drawAlongPlayback: '재생에 맞춰 그려짐',
        ExportTrajectoryDisplay.showFullPath: '처음부터 전체 표시',
      };
  static const Map<ExportPlaybackSpeed, String> speedLabels =
      <ExportPlaybackSpeed, String>{
        ExportPlaybackSpeed.normal: '원속',
        ExportPlaybackSpeed.half: '0.5배',
      };
  static const Map<ExportAfterAction, String> afterActionLabels =
      <ExportAfterAction, String>{
        ExportAfterAction.saveToGallery: BsLabels.saveToGallery,
        ExportAfterAction.share: BsLabels.share,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoExportOptions options = ref.watch(videoExportOptionsProvider);
    final VideoExportOptionsNotifier notifier = ref.read(
      videoExportOptionsProvider.notifier,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _OptionGroup(
          title: resolutionTitle,
          chips: _buildChoiceChips<ExportResolution>(
            labels: resolutionLabels,
            selected: options.resolution,
            onSelected: (ExportResolution choice) => notifier.change(
              (VideoExportOptions current) =>
                  current.copyWith(resolution: choice),
            ),
          ),
        ),
        _OptionGroup(
          title: trajectoryTitle,
          chips: _buildChoiceChips<bool>(
            labels: const <bool, String>{
              true: trajectoryIncludedLabel,
              false: trajectoryExcludedLabel,
            },
            selected: options.isTrajectoryIncluded,
            onSelected: (bool isIncluded) => notifier.change(
              (VideoExportOptions current) =>
                  current.copyWith(isTrajectoryIncluded: isIncluded),
            ),
          ),
        ),
        if (options.isTrajectoryIncluded)
          _OptionGroup(
            title: displayTitle,
            chips: _buildChoiceChips<ExportTrajectoryDisplay>(
              labels: displayLabels,
              selected: options.trajectoryDisplay,
              onSelected: (ExportTrajectoryDisplay choice) => notifier.change(
                (VideoExportOptions current) =>
                    current.copyWith(trajectoryDisplay: choice),
              ),
            ),
          ),
        _OptionGroup(
          title: speedTitle,
          chips: _buildChoiceChips<ExportPlaybackSpeed>(
            labels: speedLabels,
            selected: options.playbackSpeed,
            onSelected: (ExportPlaybackSpeed choice) => notifier.change(
              (VideoExportOptions current) =>
                  current.copyWith(playbackSpeed: choice),
            ),
          ),
        ),
        if (canChooseMirror) _buildMirrorGroup(ref),
        _OptionGroup(
          title: afterActionTitle,
          isLast: true,
          chips: _buildChoiceChips<ExportAfterAction>(
            labels: afterActionLabels,
            selected: options.afterAction,
            onSelected: (ExportAfterAction choice) => notifier.change(
              (VideoExportOptions current) =>
                  current.copyWith(afterAction: choice),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMirrorGroup(WidgetRef ref) {
    final bool isMirrored = ref.watch(
      editorProvider.select((EditorState state) => state.isMirrored),
    );
    return _OptionGroup(
      title: mirrorTitle,
      chips: _buildChoiceChips<bool>(
        labels: const <bool, String>{
          false: TrajectoryStyleOptions.offLabel,
          true: TrajectoryStyleOptions.onLabel,
        },
        selected: isMirrored,
        onSelected: (bool isChosen) {
          if (isChosen != isMirrored) {
            ref.read(editorProvider.notifier).toggleMirror();
          }
        },
      ),
    );
  }

  /// 선택지 표 > 칩 목록 (선택된 값만 강조)
  static List<Widget> _buildChoiceChips<T>({
    required Map<T, String> labels,
    required T selected,
    required ValueChanged<T> onSelected,
  }) {
    return <Widget>[
      for (final MapEntry<T, String> entry in labels.entries)
        BsFilterChip(
          label: entry.value,
          isSelected: selected == entry.key,
          onPressed: () => onSelected(entry.key),
        ),
    ];
  }
}

/// 옵션 한 묶음: 작은 제목 + 칩 줄 (칩 간격·묶음 간격은 모든 묶음이 같음)
class _OptionGroup extends StatelessWidget {
  const _OptionGroup({
    required this.title,
    required this.chips,
    this.isLast = false,
  });

  final String title;
  final List<Widget> chips;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : BsSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: BsTypography.label.copyWith(color: BsColors.textSecondary),
          ),
          const SizedBox(height: BsSpacing.sm),
          Wrap(
            spacing: BsSpacing.sm,
            runSpacing: BsSpacing.sm,
            children: chips,
          ),
        ],
      ),
    );
  }
}
