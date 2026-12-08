import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_top_bar.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 설정 계열 화면 틀: 상단 바(뒤로 + 제목) + 본문 + 하단 고정 영역 (없으면 생략)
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

  @override
  Widget build(BuildContext context) {
    final Widget? bottomAction = this.bottomAction;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BsTopBar(title: title),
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
