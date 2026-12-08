import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';

final distanceUnitProvider =
    NotifierProvider<DistanceUnitNotifier, DistanceUnit>(
      DistanceUnitNotifier.new,
    );

/// 거리를 보여 줄 단위 (앱 한 설정, 기본 미터): 저장값 불러오기, 바꾸면 바로 저장
/// 입력한 거리는 입력 단위 그대로 저장하고 보여 줄 때만 이 단위로 바꿈
class DistanceUnitNotifier extends Notifier<DistanceUnit> {
  // preferences.json: 거리 표시 단위 (meter, yard)
  static const String distanceUnitPreferenceKey = 'distanceUnit';

  // 로그 접두사
  static const String _logTag = 'distance unit';

  // 불러오기 전에 사용자가 바꾼 값은 저장값으로 덮지 않음
  bool _hasUserChanged = false;

  @override
  DistanceUnit build() {
    _loadSavedPreference();
    return DistanceUnit.meter;
  }

  Future<void> _loadSavedPreference() async {
    try {
      final String? savedName = await ref
          .read(appPreferenceStoreProvider)
          .readString(distanceUnitPreferenceKey);
      final DistanceUnit? savedUnit = DistanceUnit.fromName(savedName);
      if (savedUnit == null || _hasUserChanged || !ref.mounted) return;
      state = savedUnit;
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 단위 변경: 화면 먼저 반영 > 저장 (저장 실패는 기록만)
  Future<void> selectUnit(DistanceUnit unit) async {
    _hasUserChanged = true;
    if (state == unit) return;
    state = unit;
    AppLogger.info(_logTag, 'changed : ${unit.name}');
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeString(distanceUnitPreferenceKey, unit.name);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }
}
