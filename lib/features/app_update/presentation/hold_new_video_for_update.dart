import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/app_update_controller.dart';

/// 새 영상 시작점: 필수 안내 중이면 안내를 다시 띄우고 true (영상을 더 진행하지 않음)
bool holdNewVideoForUpdate(WidgetRef ref) {
  if (!ref.read(isNewVideoHeldForUpdateProvider)) return false;
  ref.read(appUpdateProvider.notifier).reveal();
  return true;
}
