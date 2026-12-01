import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/home/presentation/pages/home_page.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';

/// 앱 뿌리: 다크 테마 고정, 첫 화면 HomePage
class BallpenShotApp extends StatelessWidget {
  const BallpenShotApp({super.key});

  static const String appTitle = '볼펜샷';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      theme: buildBsTheme(),
      home: const HomePage(),
    );
  }
}
