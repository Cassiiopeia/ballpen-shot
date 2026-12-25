import 'package:flutter/material.dart';

import 'package:ballpen_shot/app/system_motion_scope.dart';
import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_host.dart';
import 'package:ballpen_shot/features/home/presentation/pages/home_page.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/crash_report_prompt_host.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/theme/bs_theme.dart';

/// 앱 뿌리: 다크 테마 고정, 첫 화면 HomePage
/// 개발자 도구는 개발 도구 가능 빌드(상수)에서만 감쌈
class BallpenShotApp extends StatefulWidget {
  const BallpenShotApp({super.key});

  @override
  State<BallpenShotApp> createState() => _BallpenShotAppState();
}

class _BallpenShotAppState extends State<BallpenShotApp> {
  // 개발자 도구가 시트·편집 화면을 올릴 최상위 Navigator
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (BuildContext context) =>
          AppLocalizations.of(context).appName,
      debugShowCheckedModeBanner: false,
      theme: buildBsTheme(),
      // 기기 언어를 따름 (ko·ja 가 아니면 en), 앱 안 언어 고르기 없음
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      navigatorKey: _navigatorKey,
      builder: (BuildContext context, Widget? child) {
        final Widget app = child ?? const SizedBox.shrink();
        return SystemMotionScope(
          child: AppBuildFlavor.canUseDevTools
              ? DevToolsHost(navigatorKey: _navigatorKey, child: app)
              : app,
        );
      },
      // 직전 실행이 크래시로 끝났으면 홈에서 보고서 시트 한 번
      home: const CrashReportPromptHost(child: HomePage()),
    );
  }
}
