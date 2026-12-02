import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:ballpen_shot/app/ballpen_shot_app.dart';
import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/core/logging/app_error_boundary.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_tools_overrides.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installAppErrorBoundary();
  AppLogger.info('app launch', 'started');
  runApp(
    ProviderScope(
      // 개발 도구 가능 빌드(상수)에서만 상황 흉내 덮개를 씌움
      overrides: AppBuildFlavor.canUseDevTools
          ? buildDevToolsOverrides()
          : const <Override>[],
      child: const BallpenShotApp(),
    ),
  );
}
