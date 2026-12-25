import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';

/// 화면 켜 두기가 필요한 일: analysis 분석, videoSave 여러 개 저장
enum ScreenAwakeReason { analysis, videoSave }

/// 화면 켜 두기 한 곳: 하나라도 필요하면 켜고, 모두 끝나야 끔 (한쪽이 끝나며 다른 쪽까지 끄지 않게)
class ScreenAwakeHolder {
  ScreenAwakeHolder(this._toggle);

  final Future<void> Function(bool isAwake) _toggle;
  final Set<ScreenAwakeReason> _neededReasons = <ScreenAwakeReason>{};

  /// 필요 여부 갱신 > 화면 켜 두기 적용 (실패는 기록만, 하던 일은 계속)
  Future<void> setNeeded(
    ScreenAwakeReason reason, {
    required bool isNeeded,
  }) async {
    isNeeded ? _neededReasons.add(reason) : _neededReasons.remove(reason);
    try {
      await _toggle(_neededReasons.isNotEmpty);
    } catch (error) {
      AppLogger.warning('screen awake', 'toggle failed', error: error);
    }
  }
}

final screenAwakeHolderProvider = Provider<ScreenAwakeHolder>(
  (Ref ref) => ScreenAwakeHolder(
    (bool isAwake) => WakelockPlus.toggle(enable: isAwake),
  ),
);
