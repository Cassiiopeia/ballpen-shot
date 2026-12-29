import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_layout.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 저장 화면의 글 묶음 (한 건·여러 건): 큰 진행률 > 제목 > 보조 문구 > 가는 진행 선, 없는 것은 뺌
/// 끝난 화면은 제목이 무대 화면 기준(얇고 큰 가운데 글자)
class ExportStageWords extends StatelessWidget {
  const ExportStageWords({
    super.key,
    required this.title,
    this.message,
    this.progress,
    this.isCompletion = false,
  });

  final String title;
  final String? message;
  // 0..1, null: 끝났거나 실패 (진행률·진행 선 없음)
  final double? progress;
  // true: 끝난 화면의 얇고 큰 가운데 제목
  final bool isCompletion;

  @override
  Widget build(BuildContext context) {
    final double? progress = this.progress;
    final TextAlign align =
        !isCompletion && exportStageLayout == ExportStageLayout.fullScreen
        ? TextAlign.start
        : TextAlign.center;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (progress != null)
          Text(
            PercentLabelFormatter.formatProgress(progress),
            textAlign: align,
            style: BsTypography.exportPercent,
          ),
        Text(
          KoreanLineBreak.keepWordsWhole(title),
          semanticsLabel: title,
          textAlign: align,
          style: isCompletion ? BsTypography.stageTitle : BsTypography.headline,
        ),
        if (message case final String message) ...<Widget>[
          const SizedBox(height: BsSpacing.sm),
          Text(
            KoreanLineBreak.keepWordsWhole(message),
            semanticsLabel: message,
            textAlign: align,
            style: BsTypography.body.copyWith(color: BsColors.textSecondary),
          ),
        ],
        if (progress != null) ...<Widget>[
          const SizedBox(height: BsSpacing.lg),
          _buildTrack(progress),
        ],
      ],
    );
  }

  Widget _buildTrack(double progress) => ClipRRect(
    borderRadius: BorderRadius.circular(BsRadius.pill),
    child: ColoredBox(
      color: BsColors.trackInactive,
      child: SizedBox(
        height: BsSizes.exportTrackHeight,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: progress.clamp(0, 1),
          heightFactor: 1,
          child: const ColoredBox(color: BsColors.trackActive),
        ),
      ),
    ),
  );
}
