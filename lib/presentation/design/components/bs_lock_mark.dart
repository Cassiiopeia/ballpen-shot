import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/l10n/app_localizations.dart';

import '../tokens/bs_spacing.dart';
import 'bs_pro_mark.dart';

/// 잠긴 항목 표시: 작은 PRO 표식 (설명 글 없음, 음성 안내는 '잠김')
class BsLockMark extends StatelessWidget {
  const BsLockMark({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppLocalizations.of(context).commonLocked,
      excludeSemantics: true,
      child: const BsProMark(height: BsSizes.proMarkSmallHeight),
    );
  }
}
