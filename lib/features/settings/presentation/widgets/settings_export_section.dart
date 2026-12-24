import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/video_export_defaults_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_options_panel.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_choice_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';

/// 저장 영상의 궤적: 재생에 맞춰 / 처음부터 전체 / 넣지 않음 (옵션 두 값을 한 줄로)
enum _ExportTrajectoryChoice { drawAlongPlayback, showFullPath, excluded }

/// "영상 저장" 구역: 해상도, 궤적, 배속의 시작 값 (저장 시트가 이 값으로 열림)
class SettingsExportSection extends ConsumerWidget {
  const SettingsExportSection({super.key});

  static const String sectionTitle = BsLabels.saveVideo;
  static const String trajectoryExcludedLabel = '넣지 않음';

  static final Map<_ExportTrajectoryChoice, String> _trajectoryLabels =
      <_ExportTrajectoryChoice, String>{
        _ExportTrajectoryChoice.drawAlongPlayback: EditorExportOptionsPanel
            .displayLabels[ExportTrajectoryDisplay.drawAlongPlayback]!,
        _ExportTrajectoryChoice.showFullPath: EditorExportOptionsPanel
            .displayLabels[ExportTrajectoryDisplay.showFullPath]!,
        _ExportTrajectoryChoice.excluded: trajectoryExcludedLabel,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoExportOptions saved = ref.watch(videoExportDefaultsProvider);
    final bool hasAllChoices = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllExportChoices,
      ),
    );
    final VideoExportOptions options = hasAllChoices
        ? saved
        : saved.toFreeChoices();
    final VideoExportDefaultsNotifier notifier = ref.read(
      videoExportDefaultsProvider.notifier,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsSectionLabel(sectionTitle),
        BsCardGroup(
          children: <Widget>[
            _buildChoiceRow<ExportResolution>(
              context,
              icon: BsRowIcons.resolution,
              title: EditorExportOptionsPanel.resolutionTitle,
              choiceLabels: EditorExportOptionsPanel.resolutionLabels,
              selectedValue: options.resolution,
              onSelected: (ExportResolution resolution) => notifier.change(
                (VideoExportOptions current) =>
                    current.copyWith(resolution: resolution),
              ),
            ),
            _buildChoiceRow<_ExportTrajectoryChoice>(
              context,
              icon: BsRowIcons.trajectory,
              title: EditorExportOptionsPanel.trajectoryTitle,
              choiceLabels: _trajectoryLabels,
              selectedValue: _toTrajectoryChoice(options),
              lockedChoices: hasAllChoices
                  ? const <_ExportTrajectoryChoice>{}
                  : _trajectoryLabels.keys
                        .where(
                          (_ExportTrajectoryChoice choice) =>
                              _withTrajectoryChoice(
                                options,
                                choice,
                              ).trajectoryDisplay !=
                              ExportTrajectoryDisplay.drawAlongPlayback,
                        )
                        .toSet(),
              onLockedChosen: () => unawaited(showProOfferSheet(context, ref)),
              onSelected: (_ExportTrajectoryChoice choice) => notifier.change(
                (VideoExportOptions current) =>
                    _withTrajectoryChoice(current, choice),
              ),
            ),
            _buildChoiceRow<ExportPlaybackSpeed>(
              context,
              icon: BsRowIcons.playbackSpeed,
              title: EditorExportOptionsPanel.speedTitle,
              choiceLabels: EditorExportOptionsPanel.speedLabels,
              selectedValue: options.playbackSpeed,
              lockedChoices: hasAllChoices
                  ? const <ExportPlaybackSpeed>{}
                  : ExportPlaybackSpeed.values
                        .where(
                          (ExportPlaybackSpeed speed) =>
                              speed != ExportPlaybackSpeed.normal,
                        )
                        .toSet(),
              onLockedChosen: () => unawaited(showProOfferSheet(context, ref)),
              onSelected: (ExportPlaybackSpeed speed) => notifier.change(
                (VideoExportOptions current) =>
                    current.copyWith(playbackSpeed: speed),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 줄(현재 값) > 누르면 고르기 시트
  Widget _buildChoiceRow<T>(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Map<T, String> choiceLabels,
    required T selectedValue,
    required ValueChanged<T> onSelected,
    Set<T> lockedChoices = const <Never>{},
    VoidCallback? onLockedChosen,
  }) {
    return BsListRow(
      icon: icon,
      title: title,
      valueText: choiceLabels[selectedValue],
      onPressed: () async {
        final T? chosen = await showSettingsChoiceSheet<T>(
          context,
          title: title,
          choiceLabels: choiceLabels,
          selectedValue: selectedValue,
          lockedChoices: lockedChoices,
        );
        if (chosen == null) return;
        lockedChoices.contains(chosen)
            ? onLockedChosen?.call()
            : onSelected(chosen);
      },
    );
  }

  static _ExportTrajectoryChoice _toTrajectoryChoice(
    VideoExportOptions options,
  ) {
    if (!options.isTrajectoryIncluded) return _ExportTrajectoryChoice.excluded;
    return options.isFullPathVisible
        ? _ExportTrajectoryChoice.showFullPath
        : _ExportTrajectoryChoice.drawAlongPlayback;
  }

  static VideoExportOptions _withTrajectoryChoice(
    VideoExportOptions options,
    _ExportTrajectoryChoice choice,
  ) => switch (choice) {
    _ExportTrajectoryChoice.excluded => options.copyWith(
      isTrajectoryIncluded: false,
    ),
    _ExportTrajectoryChoice.drawAlongPlayback => options.copyWith(
      isTrajectoryIncluded: true,
      trajectoryDisplay: ExportTrajectoryDisplay.drawAlongPlayback,
    ),
    _ExportTrajectoryChoice.showFullPath => options.copyWith(
      isTrajectoryIncluded: true,
      trajectoryDisplay: ExportTrajectoryDisplay.showFullPath,
    ),
  };
}
