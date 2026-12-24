import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_selection_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_choice_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_sheet_title.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 설정 값 하나 고르기 시트: 선택지 줄 목록 + 지금 값 체크 > 고른 값 (닫으면 null)
Future<T?> showSettingsChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> choiceLabels,
  required T selectedValue,
  Set<T> lockedChoices = const <Never>{},
}) {
  return showBsBottomSheet<T>(
    context: context,
    builder: (BuildContext sheetContext) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSheetTitle(title),
        const SizedBox(height: BsSpacing.md),
        for (final (int index, MapEntry<T, String> choice)
            in choiceLabels.entries.indexed) ...<Widget>[
          if (index > 0) const SizedBox(height: BsSpacing.sm),
          BsSheetChoiceRow(
            title: choice.value,
            isSelected: choice.key == selectedValue,
            trailing: lockedChoices.contains(choice.key)
                ? const BsLockMark()
                : BsSelectionMark(isSelected: choice.key == selectedValue),
            onPressed: () => Navigator.of(sheetContext).pop(choice.key),
          ),
        ],
      ],
    ),
  );
}
