import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/file_app_preference_store.dart';

/// 가속 분석 표식 (#320): 가속 장치로 분석을 시작하면 running, 끝(성공·실패·취소 공통)에 지움
/// 다음 실행에서 running 이 남아 있으면 직전 프로세스가 가속 분석 중에 꺼진 것 > interrupted 로 바꾸고 CPU 사용
/// interrupted 는 개발자 도구에서 장치를 다시 고를 때까지 유지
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

  /// 분석 끝·장치 다시 고름 (interrupted 도 지움)
  Future<void> clear() =>
      _store.writeString(acceleratorRunPreferenceKey, _noRun);
}
