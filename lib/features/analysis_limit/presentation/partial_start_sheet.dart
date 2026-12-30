import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 남은 수만큼만 시작할지의 답: 시작, PRO 보기 (null: 닫음 > 아무것도 시작하지 않음)
enum PartialStartChoice { start, showPro }

/// 남은 수보다 많이 골랐을 때: 시작할 영상 그림 > N개 분석 시작 / PRO 보기 / 닫기
Future<PartialStartChoice?> showPartialStartSheet(
  BuildContext context, {
  required List<Shot> startingShots,
  required ShotLibraryState library,
}) => showBsBottomSheet<PartialStartChoice>(
  context: context,
  builder: (BuildContext sheetContext) {
    final AppLocalizations texts = AppLocalizations.of(sheetContext);
    void choose(PartialStartChoice? choice) =>
        Navigator.of(sheetContext).pop(choice);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 어떤 영상이 시작되는지 그림으로
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: BsSpacing.xs,
          children: <Widget>[
            for (final Shot shot in startingShots)
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(BsRadius.sm),
                  child: SizedBox(
                    width: BsSizes.partialStartPreviewWidth,
                    height: BsSizes.partialStartPreviewHeight,
                    child: ShotTilePreview(
                      shot: shot,
                      thumbnailFilePath: library.resolveFilePath(
                        shot.thumbnailRelativePath,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: BsSpacing.lg),
        BsHeadline(texts.limitStartSomeTitle(startingShots.length)),
        const SizedBox(height: BsSpacing.xs),
        BsWordText(
          texts.limitStartSomeRest,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xl),
        BsPillButton(
          label: texts.limitStartSomeConfirm(startingShots.length),
          isExpanded: true,
          isPrimary: true,
          onPressed: () => choose(PartialStartChoice.start),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.limitOffer(texts.appName),
          isExpanded: true,
          onPressed: () => choose(PartialStartChoice.showPro),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.commonClose,
          isExpanded: true,
          isTextOnly: true,
          onPressed: () => choose(null),
        ),
      ],
    );
  },
);
