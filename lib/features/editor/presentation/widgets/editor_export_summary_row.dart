import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_options_panel.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 접은 저장 옵션: 「옵션」 … 지금 값 (기본값에서 바꾼 값은 흰색). 누르면 펼침
class EditorExportSummaryRow extends ConsumerWidget {
  const EditorExportSummaryRow({
    super.key,
    required this.mirrorChoice,
    required this.onPressed,
  });

  final ValueNotifier<bool>? mirrorChoice;
  final VoidCallback onPressed;

  // 값 안의 띄어쓰기는 줄바꿈 없는 칸: 줄은 값과 값 사이에서만 바뀜
  static const String _unbreakableSpace = '\u00A0';
  static const String _separator = '$_unbreakableSpace· ';
  static const String _zeroWidthJoiner = '\u200D';
  static final RegExp _kanaOrKanji = RegExp('[\u3040-\u30ff\u3400-\u9fff]');

  static const Widget _chevron = Icon(
    Icons.expand_more_rounded,
    size: BsSizes.icon,
    color: BsColors.textMeta,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final VideoExportOptions options = ref.watch(
      effectiveVideoExportOptionsProvider,
    );
    final ValueNotifier<bool>? choice = mirrorChoice;
    if (choice == null) {
      return _buildRow(context, options, isMirrored: false);
    }
    return ValueListenableBuilder<bool>(
      valueListenable: choice,
      builder: (context, isMirrored, child) =>
          _buildRow(context, options, isMirrored: isMirrored),
    );
  }

  Widget _buildRow(
    BuildContext context,
    VideoExportOptions options, {
    required bool isMirrored,
  }) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final List<({String text, bool isChanged})> values = _describeValues(
      texts,
      options,
      isMirrored: isMirrored,
    );
    return BsPressable(
      semanticLabel:
          '${texts.editorExportOptions} '
          '${values.map((value) => value.text).join(', ')}',
      pressedScale: BsMotion.surfacePressedScale,
      onPressed: onPressed,
      child: BsCardGroup(
        style: BsSurfaceStyle.raised,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BsSpacing.cardInset,
              vertical: BsSpacing.md,
            ),
            child: BsTypography.isLargeText(context)
                ? _buildStacked(texts, values)
                : _buildOneLine(texts, values),
          ),
        ],
      ),
    );
  }

  Widget _buildOneLine(
    AppLocalizations texts,
    List<({String text, bool isChanged})> values,
  ) => Row(
    children: <Widget>[
      Text(texts.editorExportOptions, style: BsTypography.sectionTitle),
      const SizedBox(width: BsSpacing.md),
      Expanded(child: _buildValues(values, textAlign: TextAlign.end)),
      const SizedBox(width: BsSpacing.xs),
      _chevron,
    ],
  );

  /// 큰 글자: 값을 이름 아래 전체 폭으로 (옆에 두면 낱말이 갈림)
  Widget _buildStacked(
    AppLocalizations texts,
    List<({String text, bool isChanged})> values,
  ) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Text(
              texts.editorExportOptions,
              style: BsTypography.sectionTitle,
            ),
          ),
          _chevron,
        ],
      ),
      const SizedBox(height: BsSpacing.xs),
      _buildValues(values, textAlign: TextAlign.start),
    ],
  );

  /// 값 하나가 두 줄로 갈리지 않게 이음 (가나·한자는 글자 사이에도)
  static String _keepTogether(String value) {
    final String joined = _kanaOrKanji.hasMatch(value)
        ? value.runes.map(String.fromCharCode).join(_zeroWidthJoiner)
        : KoreanLineBreak.keepWordsWhole(value);
    return joined.replaceAll(' ', _unbreakableSpace);
  }

  Widget _buildValues(
    List<({String text, bool isChanged})> values, {
    required TextAlign textAlign,
  }) {
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          for (final (int index, value) in values.indexed) ...<InlineSpan>[
            if (index > 0) const TextSpan(text: _separator),
            TextSpan(
              text: _keepTogether(value.text),
              style: value.isChanged
                  ? const TextStyle(color: BsColors.textPrimary)
                  : null,
            ),
          ],
        ],
      ),
      textAlign: textAlign,
      style: BsTypography.body.copyWith(color: BsColors.textSecondary),
    );
  }

  /// 펼친 판의 선택지 이름 그대로, 판에 없는 줄(궤적 뺀 표시 방식, 끈 반전)은 생략
  static List<({String text, bool isChanged})> _describeValues(
    AppLocalizations texts,
    VideoExportOptions options, {
    required bool isMirrored,
  }) {
    const VideoExportOptions defaults = VideoExportOptions();
    return <({String text, bool isChanged})>[
      (
        text: EditorExportOptionsPanel.toResolutionLabels(
          texts,
        )[options.resolution]!,
        isChanged: options.resolution != defaults.resolution,
      ),
      (
        text: EditorExportOptionsPanel.toTrajectoryLabels(
          texts,
        )[options.isTrajectoryIncluded]!,
        isChanged:
            options.isTrajectoryIncluded != defaults.isTrajectoryIncluded,
      ),
      if (options.isTrajectoryIncluded)
        (
          text: EditorExportOptionsPanel.toDisplayLabels(
            texts,
          )[options.trajectoryDisplay]!,
          isChanged: options.trajectoryDisplay != defaults.trajectoryDisplay,
        ),
      (
        text: EditorExportOptionsPanel.toSpeedLabels(
          texts,
        )[options.playbackSpeed]!,
        isChanged: options.playbackSpeed != defaults.playbackSpeed,
      ),
      if (isMirrored) (text: texts.editorMirror, isChanged: true),
    ];
  }
}
