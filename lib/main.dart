import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/app/ballpen_shot_app.dart';
import 'package:ballpen_shot/core/logging/app_error_boundary.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installAppErrorBoundary();
  AppLogger.info('app launch', 'started');
  runApp(const ProviderScope(child: BallpenShotApp()));
}
