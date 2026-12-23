import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/export_logo.dart';
import 'package:ballpen_shot/features/editor/application/export_logo_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/export_logo_sheet.dart';
import 'package:ballpen_shot/features/editor/application/trajectory_style_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 영상 저장 옵션 선택: 해상도, 궤적 포함, 궤적 표시 방식, 배속을 칩 줄로 고름
/// 내 로고 줄: 없음, 넣기, 로고 바꾸기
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
  static const String logoTitle = '내 로고';
  static const String logoOffLabel = '없음';
  static const String logoOnLabel = '넣기';
  static const String logoEditLabel = '로고 바꾸기';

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
        _buildLogoGroup(context, ref),
        _OptionGroup(
          title: speedTitle,
          isLast: mirrorChoice == null,
          chips: _buildChoiceChips<ExportPlaybackSpeed>(
            labels: speedLabels,
            selected: options.playbackSpeed,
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

  /// 없음 / 넣기 (등록 전이면 넣기를 누를 때 로고 시트), 넣는 중이면 바꾸기
  Widget _buildLogoGroup(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isProOfferedProvider)) return const SizedBox.shrink();
    final ExportLogo logo = ref.watch(exportLogoProvider);
    final ExportLogoNotifier notifier = ref.read(exportLogoProvider.notifier);
    return _OptionGroup(
      title: logoTitle,
      chips: <Widget>[
        ..._buildChoiceChips<bool>(
          labels: const <bool, String>{false: logoOffLabel, true: logoOnLabel},
          selected: logo.isApplied,
          onSelected: (bool isOn) {
            if (isOn && logo.imagePath == null) {
              unawaited(showExportLogoSheet(context));
              return;
            }
            unawaited(notifier.setOn(isOn: isOn));
          },
        ),
        if (logo.isApplied)
          BsFilterChip(
            label: logoEditLabel,
            isSelected: false,
            onPressed: () => unawaited(showExportLogoSheet(context)),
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
