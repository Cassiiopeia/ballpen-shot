import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/presentation/design/components/bs_free_note.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/presentation/design/components/bs_filter_chip.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 영상 저장 옵션 선택: 해상도, 궤적 포함, 궤적 표시 방식, 배속을 칩 줄로 고름

/// 편집 화면에서 열면 좌우 반전 줄 추가 (이번 출력에만 적용)
/// 궤적을 빼면 궤적 표시 방식 줄은 숨김 (고를 의미가 없음)
class EditorExportOptionsPanel extends ConsumerWidget {
  const EditorExportOptionsPanel({super.key, this.mirrorChoice});

  final ValueNotifier<bool>? mirrorChoice;

  /// 해상도 선택지 이름 (설정의 저장 기본값과 같이 씀)
  static Map<ExportResolution, String> toResolutionLabels(
    AppLocalizations texts,
  ) => <ExportResolution, String>{
    ExportResolution.original: texts.exportResolutionOriginal,
    ExportResolution.p1080: '1080p',
    ExportResolution.p720: '720p',
  };

  /// 선택지 이름 (접은 요약 줄과 같이 씀)
  static Map<bool, String> toTrajectoryLabels(AppLocalizations texts) =>
      <bool, String>{
        true: texts.editorWithLine,
        false: texts.editorOriginalVideo,
      };

  static Map<ExportTrajectoryDisplay, String> toDisplayLabels(
    AppLocalizations texts,
  ) => <ExportTrajectoryDisplay, String>{
    ExportTrajectoryDisplay.drawAlongPlayback: texts.exportDrawAlong,
    ExportTrajectoryDisplay.showFullPath: texts.exportFullPath,
  };

  static Map<ExportPlaybackSpeed, String> toSpeedLabels(
    AppLocalizations texts,
  ) => <ExportPlaybackSpeed, String>{
    ExportPlaybackSpeed.normal: texts.exportSpeedNormal,
    ExportPlaybackSpeed.half: texts.exportSpeedHalf,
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
    final AppLocalizations texts = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _OptionGroup(
          title: texts.exportResolution,
          chips: _buildChoiceChips<ExportResolution>(
            labels: toResolutionLabels(texts),
            selected: options.resolution,
            onSelected: (ExportResolution choice) => notifier.change(
              (VideoExportOptions current) =>
                  current.copyWith(resolution: choice),
            ),
          ),
        ),
        _OptionGroup(
          title: texts.exportTrajectory,
          chips: _buildChoiceChips<bool>(
            labels: toTrajectoryLabels(texts),
            selected: options.isTrajectoryIncluded,
            onSelected: (bool isIncluded) => notifier.change(
              (VideoExportOptions current) =>
                  current.copyWith(isTrajectoryIncluded: isIncluded),
            ),
          ),
        ),
        if (options.isTrajectoryIncluded)
          _OptionGroup(
            title: texts.editorTrajectoryDisplay,
            freeName: hasAllChoices
                ? null
                : toDisplayLabels(
                    texts,
                  )[ExportTrajectoryDisplay.drawAlongPlayback],
            chips: _buildChoiceChips<ExportTrajectoryDisplay>(
              labels: toDisplayLabels(texts),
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
          title: texts.exportSpeed,
          freeName: hasAllChoices
              ? null
              : toSpeedLabels(texts)[ExportPlaybackSpeed.normal],
          isLast: mirrorChoice == null,
          chips: _buildChoiceChips<ExportPlaybackSpeed>(
            labels: toSpeedLabels(texts),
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
                _buildMirrorGroup(texts, choice, isMirrored),
          ),
      ],
    );
  }

  Widget _buildMirrorGroup(
    AppLocalizations texts,
    ValueNotifier<bool> choice,
    bool isMirrored,
  ) {
    return _OptionGroup(
      title: texts.editorMirror,
      isLast: true,
      chips: _buildChoiceChips<bool>(
        labels: <bool, String>{false: texts.commonOff, true: texts.commonOn},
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
    this.freeName,
    this.isLast = false,
  });

  final String title;
  // 잠긴 선택이 있는 묶음에서 무료인 값 (null: 잠기지 않음)
  final String? freeName;
  final List<Widget> chips;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : BsSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: BsSpacing.sm,
            children: <Widget>[
              Text(
                title,
                style: BsTypography.label.copyWith(
                  color: BsColors.textSecondary,
                ),
              ),
              if (freeName case final String name) BsFreeNote(name),
            ],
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
