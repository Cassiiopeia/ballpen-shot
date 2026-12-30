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
    final List<ProSaveItem> shownItems = <ProSaveItem>[
      for (final ProSaveItem proItem in ProSaveItem.values)
        if (items.contains(proItem)) proItem,
    ];
    final String itemLine = shownItems
        .map((ProSaveItem proItem) => _toItemName(texts, proItem))
        .join(' · ');
    final String freeLine = texts.proSaveFreeResult(
      <String>{
        for (final ProSaveItem proItem in shownItems)
          _toFreeValueName(texts, proItem),
      }.join(', '),
    );
    // 선이 바뀌는 저장만 '투어', 그 밖은 '무료'
    final bool isLineIncluded =
        items.contains(ProSaveItem.line) || items.contains(ProSaveItem.bounce);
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _buildLine(itemLine, BsColors.textPrimary),
                const SizedBox(height: BsSpacing.xs),
                _buildLine(freeLine, BsColors.textSecondary),
              ],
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
          label: isLineIncluded ? texts.proSaveAsTour : texts.proSaveAsFree,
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

Widget _buildLine(String text, Color color) => Text(
  KoreanLineBreak.keepWordsWhole(text),
  semanticsLabel: text,
  style: BsTypography.caption.copyWith(color: color),
);

// 앱의 다른 화면(비교표·저장 옵션)과 같은 이름
String _toItemName(AppLocalizations texts, ProSaveItem item) => switch (item) {
  ProSaveItem.line => texts.proSaveItemLine,
  ProSaveItem.bounce => texts.editorBounce,
  ProSaveItem.slowMotion => texts.proRowSlowMotion,
  ProSaveItem.halfSpeed => texts.exportSpeedHalf,
  ProSaveItem.fullPath => texts.exportFullPath,
  ProSaveItem.scorecard => texts.proRowScorecard,
};

// 무료로 저장했을 때의 값
String _toFreeValueName(AppLocalizations texts, ProSaveItem item) =>
    switch (item) {
      ProSaveItem.line => texts.proSaveFreeLine,
      ProSaveItem.bounce => texts.proSaveFreeBounce,
      ProSaveItem.slowMotion ||
      ProSaveItem.halfSpeed => texts.exportSpeedNormal,
      ProSaveItem.fullPath => texts.exportDrawAlong,
      ProSaveItem.scorecard => texts.proSaveFreeScorecard,
    };
