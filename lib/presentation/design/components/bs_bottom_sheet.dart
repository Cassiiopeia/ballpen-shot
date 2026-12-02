import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' show showModalBottomSheet;

import '../tokens/bs_colors.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';
import 'bs_glass_panel.dart';

/// 하단 시트 표시: 유리 패널 + 화면 가장자리 여백, 바깥 탭으로 닫힘
/// 화면 코드는 showModalBottomSheet 대신 이것을 씀 (결과: 시트가 pop한 값)
Future<T?> showBsBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  // false: 바깥 탭·끌어내리기로 닫히지 않음 (진행 중 시트)
  bool isDismissible = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    backgroundColor: BsColors.transparent,
    barrierColor: BsColors.scrim,
    elevation: 0,
    builder: (BuildContext sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(BsSpacing.screenEdge),
        child: BsGlassPanel(
          radius: BsRadius.xl,
          padding: const EdgeInsets.all(BsSpacing.xl),
          child: builder(sheetContext),
        ),
      ),
    ),
  );
}
