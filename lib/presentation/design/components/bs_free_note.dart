import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/l10n/app_localizations.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_typography.dart';

/// 잠긴 묶음의 제목 옆 한마디: 무료로 되는 값 (카드·칸마다 표시를 달지 않음)
class BsFreeNote extends StatelessWidget {
  const BsFreeNote(this.freeName, {super.key});

  // 그 묶음에서 무료인 값의 이름
  final String freeName;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final String note = texts.proFreeNote(freeName);
    return Semantics(
      label: '$note, ${texts.commonLocked}',
      excludeSemantics: true,
      child: Text(
        note,
        style: BsTypography.caption.copyWith(color: BsColors.textMeta),
      ),
    );
  }
}
