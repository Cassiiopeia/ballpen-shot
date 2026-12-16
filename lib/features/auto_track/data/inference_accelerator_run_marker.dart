import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';

/// 가속 분석 표식 (#320): 가속 장치로 분석을 시작하면 running, 끝(성공·실패·취소 공통)에 지움
/// 다음 실행에서 running 이 남아 있으면 직전 프로세스가 가속 분석 중에 꺼진 것 > interrupted 로 바꾸고 CPU 사용
/// interrupted 는 첫 실행 측정이 끊긴 횟수를 센 뒤, 또는 개발자 도구에서 장치를 다시 고를 때 지움
class InferenceAcceleratorRunMarker {
  InferenceAcceleratorRunMarker(this._store);

  /// 앱 지원 폴더 파일 저장소 ({앱 지원 폴더}/inference_marker/preferences.json, 설정 파일과 따로 둠)
  factory InferenceAcceleratorRunMarker.inApplicationSupport() =>
      InferenceAcceleratorRunMarker(
        FileAppPreferenceStore(resolveDirectory: _resolveMarkerDirectory),
      );

  // inference_marker/preferences.json: '' 없음, 'running:CoreML' 가속 분석 중, 'interrupted:CoreML' 가속 분석 중 앱 종료
  static const String acceleratorRunPreferenceKey = 'acceleratorRun';
  static const String _markerDirectoryName = 'inference_marker';
  static const String _runningPrefix = 'running:';
  static const String _interruptedPrefix = 'interrupted:';
  static const String _noRun = '';
  // inference_marker/preferences.json: '{횟수}@{버전}' 연달아 끊긴 횟수, '' 없음
  static const String interruptionCountPreferenceKey =
      'acceleratorInterruptions';
  static const String _countSeparator = '@';

  final AppPreferenceStore _store;

  static Future<Directory> _resolveMarkerDirectory() async {
    final Directory supportDirectory = await getApplicationSupportDirectory();
    return Directory('${supportDirectory.path}/$_markerDirectoryName');
  }

  /// 앱 시작 판정: 직전 가속 분석이 끝나지 않았으면 interrupted 로 바꿈 > 끊긴 장치 이름 (없으면 null)
  Future<String?> readInterruptedAccelerator() async {
    final String storedRun =
        await _store.readString(acceleratorRunPreferenceKey) ?? _noRun;
    if (storedRun.startsWith(_interruptedPrefix)) {
      return storedRun.substring(_interruptedPrefix.length);
    }
    if (!storedRun.startsWith(_runningPrefix)) return null;
    final String acceleratorLabel = storedRun.substring(_runningPrefix.length);
    await _store.writeString(
      acceleratorRunPreferenceKey,
      '$_interruptedPrefix$acceleratorLabel',
    );
    return acceleratorLabel;
  }

  Future<void> markRunning(String acceleratorLabel) => _store.writeString(
    acceleratorRunPreferenceKey,
    '$_runningPrefix$acceleratorLabel',
  );

  /// 끊김 1회 더함 > 같은 버전에서 연달아 끊긴 횟수
  Future<int> recordInterruption(String version) async {
    final String stored =
        await _store.readString(interruptionCountPreferenceKey) ?? _noRun;
    final int separator = stored.indexOf(_countSeparator);
    final bool isSameVersion =
        separator > 0 && stored.substring(separator + 1) == version;
    final int count =
        (isSameVersion
            ? int.tryParse(stored.substring(0, separator)) ?? 0
            : 0) +
        1;
    await _store.writeString(
      interruptionCountPreferenceKey,
      '$count$_countSeparator$version',
    );
    return count;
  }

  /// 가속 분석이 끝까지 돌았거나 다시 고름: 연달아 끊긴 횟수 0
  Future<void> resetInterruptions() =>
      _store.writeString(interruptionCountPreferenceKey, _noRun);

  /// 분석 끝·장치 다시 고름 (interrupted 도 지움)
  Future<void> clear() =>
      _store.writeString(acceleratorRunPreferenceKey, _noRun);
}
