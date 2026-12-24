import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_icon_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 상단 바: 왼쪽 원형 뒤로, 가운데 제목, 오른쪽 원형 버튼(있을 때)
class BsTopBar extends StatelessWidget {
  const BsTopBar({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          BsIconButton(
            icon: Icons.arrow_back_rounded,
            semanticLabel: AppLocalizations.of(context).commonBack,
            isOutlinedCircle: true,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: BsTypography.barTitle,
              ),
            ),
          ),
          SizedBox.square(dimension: BsSizes.touchTarget, child: trailing),
        ],
      ),
    );
  }
}
