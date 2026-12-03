import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 설정 계열 화면 틀: 머리 줄(뒤로 + 제목) + 본문 + 하단 고정 영역 (없으면 생략)
class SettingsScreenScaffold extends StatelessWidget {
  const SettingsScreenScaffold({
    super.key,
    required this.title,
    required this.body,
    this.bottomAction,
  });

  final String title;
  final Widget body;
  final Widget? bottomAction;

  static const String _backLabel = '뒤로';

  @override
  Widget build(BuildContext context) {
    final Widget? bottomAction = this.bottomAction;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(BsSpacing.screenEdge),
              child: Row(
                children: <Widget>[
                  BsIconButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    semanticLabel: _backLabel,
                    hasBackground: false,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: BsSpacing.md),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BsTypography.largeTitle,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
            if (bottomAction != null)
              Padding(
                padding: const EdgeInsets.all(BsSpacing.screenEdge),
                child: bottomAction,
              ),
          ],
        ),
      ),
    );
  }
}
