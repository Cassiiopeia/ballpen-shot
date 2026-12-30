import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/editor/application/pro_save_content.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 저장 방법: PRO 를 사서 그대로, 무료 값으로
enum ProSaveChoice { withPro, asFree }

/// 저장 전 안내 창: 들어 있는 PRO 항목 한 줄 > PRO로 저장 / 투어로 저장 / 닫기 (null)
Future<ProSaveChoice?> showProSaveSheet(
  BuildContext context,
  Set<ProSaveItem> items,
) => showBsBottomSheet<ProSaveChoice>(
  context: context,
  builder: (BuildContext sheetContext) {
    final AppLocalizations texts = AppLocalizations.of(sheetContext);
    final String itemLine = <String>[
      for (final ProSaveItem proItem in ProSaveItem.values)
        if (items.contains(proItem))
          switch (proItem) {
            ProSaveItem.line => texts.proSaveItemLine,
            ProSaveItem.bounce => texts.proSaveItemBounce,
            ProSaveItem.slowMotion => texts.proSaveItemSlowMotion,
            ProSaveItem.scorecard => texts.proSaveItemScorecard,
          },
    ].join(' · ');
    void choose(ProSaveChoice? choice) =>
        Navigator.of(sheetContext).pop(choice);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSheetTitle(texts.proSaveTitle),
        const SizedBox(height: BsSpacing.sm),
        // 큰 글자에서 글이 길어지면 안에서 스크롤, 버튼은 늘 보임
        Flexible(
          child: SingleChildScrollView(
            child: Text(
              KoreanLineBreak.keepWordsWhole(itemLine),
              semanticsLabel: itemLine,
              style: BsTypography.caption.copyWith(
                color: BsColors.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.lg),
        BsPillButton(
          label: texts.proSaveWithPro,
          isPrimary: true,
          isExpanded: true,
          onPressed: () => choose(ProSaveChoice.withPro),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.proSaveAsFree,
          isExpanded: true,
          onPressed: () => choose(ProSaveChoice.asFree),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.commonClose,
          isExpanded: true,
          onPressed: () => choose(null),
        ),
      ],
    );
  },
);
