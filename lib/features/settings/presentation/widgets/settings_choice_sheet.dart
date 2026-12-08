import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';

/// 설정 값 하나 고르기 시트: 선택지 줄 목록 + 지금 값 체크 > 고른 값 (닫으면 null)
Future<T?> showSettingsChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> choiceLabels,
  required T selectedValue,
}) {
  return showBsBottomSheet<T>(
    context: context,
    builder: (BuildContext sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: BsSpacing.xs),
          child: BsSheetTitle(title),
        ),
        const SizedBox(height: BsSpacing.md),
        BsCardGroup(
          style: BsSurfaceStyle.raised,
          children: <Widget>[
            for (final MapEntry<T, String> choice in choiceLabels.entries)
              BsListRow(
                title: choice.value,
                trailing: BsSelectionMark(
                  isSelected: choice.key == selectedValue,
                ),
                isToggledOn: choice.key == selectedValue,
                haptic: BsHaptics.selection,
                onPressed: () => Navigator.of(sheetContext).pop(choice.key),
              ),
          ],
        ),
      ],
    ),
  );
}
