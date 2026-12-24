import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_option_choices.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 저장 옵션 선택: 해상도, 궤적 포함, 궤적 표시 방식, 배속을 칩 줄로 고름

/// 편집 화면에서 열면 좌우 반전 줄 추가 (이번 출력에만 적용)
/// 궤적을 빼면 궤적 표시 방식 줄은 숨김 (고를 의미가 없음)
class EditorExportOptionsPanel extends ConsumerWidget {
  const EditorExportOptionsPanel({super.key, this.mirrorChoice});

  final ValueNotifier<bool>? mirrorChoice;

  static const String resolutionTitle = '해상도';
  static const String trajectoryTitle = '궤적';
  static const String displayTitle = '궤적 표시';
  static const String speedTitle = '배속';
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
        ExportPlaybackSpeed.normal: '원래 속도',
        ExportPlaybackSpeed.half: '0.5배',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoExportOptions options = ref.watch(
      effectiveVideoExportOptionsProvider,
    );
    final bool hasAllChoices = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllExportChoices,
      ),
    );
    void showOffer() => unawaited(showProOfferSheet(context, ref));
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
              isLocked: (ExportTrajectoryDisplay choice) =>
                  !hasAllChoices &&
                  choice != ExportTrajectoryDisplay.drawAlongPlayback,
              onLockedPressed: showOffer,
              onSelected: (ExportTrajectoryDisplay choice) => notifier.change(
                (VideoExportOptions current) =>
                    current.copyWith(trajectoryDisplay: choice),
              ),
            ),
          ),
        _OptionGroup(
          title: speedTitle,
          isLast: mirrorChoice == null,
          chips: _buildChoiceChips<ExportPlaybackSpeed>(
            labels: speedLabels,
            selected: options.playbackSpeed,
            isLocked: (ExportPlaybackSpeed choice) =>
                !hasAllChoices && choice != ExportPlaybackSpeed.normal,
            onLockedPressed: showOffer,
            onSelected: (ExportPlaybackSpeed choice) => notifier.change(
              (VideoExportOptions current) =>
                  current.copyWith(playbackSpeed: choice),
            ),
          ),
        ),
        if (mirrorChoice case final ValueNotifier<bool> choice)
          ValueListenableBuilder<bool>(
            valueListenable: choice,
            builder: (context, isMirrored, child) =>
                _buildMirrorGroup(choice, isMirrored),
          ),
      ],
    );
  }

  Widget _buildMirrorGroup(ValueNotifier<bool> choice, bool isMirrored) {
    return _OptionGroup(
      title: mirrorTitle,
      isLast: true,
      chips: _buildChoiceChips<bool>(
        labels: const <bool, String>{
          false: TrajectoryStyleOptions.offLabel,
          true: TrajectoryStyleOptions.onLabel,
        },
        selected: isMirrored,
        onSelected: (bool isChosen) => choice.value = isChosen,
      ),
    );
  }

  /// 선택지 표 > 칩 목록 (선택된 값만 강조)
  static List<Widget> _buildChoiceChips<T>({
    required Map<T, String> labels,
    required T selected,
    required ValueChanged<T> onSelected,
    bool Function(T choice)? isLocked,
    VoidCallback? onLockedPressed,
  }) {
    return <Widget>[
      for (final MapEntry<T, String> entry in labels.entries)
        BsFilterChip(
          label: entry.value,
          isSelected: selected == entry.key,
          isLocked: isLocked?.call(entry.key) ?? false,
          onPressed: () => (isLocked?.call(entry.key) ?? false)
              ? onLockedPressed?.call()
              : onSelected(entry.key),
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
