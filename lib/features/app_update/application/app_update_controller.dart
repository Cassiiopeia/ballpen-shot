import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/app_config.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/settings/application/external_link_opener.dart';

import '../domain/app_update_offer.dart';
import '../domain/app_update_snooze.dart';
import '../domain/app_update_source.dart';
import 'app_update_providers.dart';

/// 안내 단계: offered 권하는 중, downloading 앱 안에서 받는 중, downloaded 다시 시작 대기
enum AppUpdatePhase { offered, downloading, downloaded }

/// 안내 상태 (null: 안내할 것 없음)
/// isHidden: 필수 안내를 닫고 기존 샷을 보는 중 (새 영상에서 다시 띄움)
typedef AppUpdateState = ({
  AppUpdateOffer offer,
  AppUpdatePhase phase,
  bool isHidden,
});

final appUpdateProvider =
    NotifierProvider<AppUpdateController, AppUpdateState?>(
      AppUpdateController.new,
    );

/// 새 영상 분석을 업데이트 뒤로 미루는가 (필수일 때만. 기존 샷 보기·내보내기와 진행 중인 일은 막지 않음)
final isNewVideoHeldForUpdateProvider = Provider<bool>(
  (Ref ref) => ref.watch(appUpdateProvider)?.offer.isRequired ?? false,
);

/// 업데이트 안내: 확인 > 권함 > 나중에(하루) 또는 받기 > 다시 시작
/// 어느 단계가 실패해도 앱 사용을 막지 않음
class AppUpdateController extends Notifier<AppUpdateState?> {
  // preferences.json: 마지막으로 "나중에"를 누른 시각 (ISO 8601)
  static const String postponedAtPreferenceKey = 'appUpdatePostponedAt';

  // preferences.json: 지금 설치된 판을 처음 본 시각 ({버전+빌드}|{ISO 8601})
  static const String installRecordPreferenceKey = 'appUpdateInstallRecord';

  static const String _logTag = 'app update';

  static final Uri _previewStorePage = Uri.parse(AppConfig.appStorePageUrl);

  // 같은 실행에서 스토어를 다시 묻는 최소 간격 (앱으로 돌아올 때마다 묻지 않음)
  static const Duration _minimumCheckInterval = Duration(hours: 6);

  DateTime? _lastCheckedAt;

  bool _isChecking = false;

  @override
  AppUpdateState? build() => null;

  /// 스토어 확인: 받을 수 있는 새 판이 있고 쉬는 기간이 아니면 권함 (필수는 늘 권함)
  Future<void> check() async {
    final AppUpdateSource? source = ref.read(appUpdateSourceProvider);
    if (source == null || state != null || _isChecking) return;
    final DateTime? lastCheckedAt = _lastCheckedAt;
    if (lastCheckedAt != null &&
        DateTime.now().difference(lastCheckedAt) < _minimumCheckInterval) {
      return;
    }
    _isChecking = true;
    _lastCheckedAt = DateTime.now();
    try {
      final install = await ref.read(storeInstallProvider.future);
      if (install == null || !ref.mounted) return;
      // 오프라인이어도 설치 시각은 남김
      final DateTime installedAt = await _readInstalledAt(
        '${install.version}+${install.versionCode}',
      );
      if (!ref.mounted) return;
      final AppUpdateOffer? offer = await source.findOffer((
        installedVersion: install.version,
        installedVersionCode: install.versionCode,
        packageName: install.packageName,
      ));
      if (offer == null || !ref.mounted) return;
      if (!offer.isRequired && await _isQuiet(installedAt)) return;
      if (ref.mounted) _show(offer, AppUpdatePhase.offered);
    } catch (error) {
      AppLogger.warning(_logTag, 'check failed', error: error);
    } finally {
      _isChecking = false;
    }
  }

  /// "나중에": 안내를 닫고 며칠 동안 다시 띄우지 않음
  /// 필수 안내는 화면만 닫음 (기존 샷 보기·내보내기)
  Future<void> postpone() async {
    final AppUpdateState? current = state;
    if (current == null) return;
    if (current.offer.isRequired) {
      _show(current.offer, current.phase, isHidden: true);
      return;
    }
    state = null;
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeString(
            postponedAtPreferenceKey,
            DateTime.now().toIso8601String(),
          );
    } catch (error) {
      AppLogger.warning(_logTag, 'postpone save failed', error: error);
    }
  }

  /// "지금 업데이트": 앱 안에서 받기 > 안 되면 스토어 열기, 사용자가 취소하면 그대로
  Future<void> update() async {
    final AppUpdateState? current = state;
    final AppUpdateSource? source = ref.read(appUpdateSourceProvider);
    if (current == null || current.phase != AppUpdatePhase.offered) return;
    // 흉내(디버그·테스트 빌드)는 확인처가 없어 스토어만 엶
    if (source == null) {
      await ref.read(externalLinkOpenerProvider)(current.offer.storePage);
      return;
    }
    _show(current.offer, AppUpdatePhase.downloading);
    final AppUpdateDownload downloadOutcome = await source.download();
    if (!ref.mounted) return;
    _show(
      current.offer,
      downloadOutcome == AppUpdateDownload.downloaded
          ? AppUpdatePhase.downloaded
          : AppUpdatePhase.offered,
    );
    if (downloadOutcome == AppUpdateDownload.unavailable) {
      await ref.read(externalLinkOpenerProvider)(current.offer.storePage);
    }
  }

  /// 받아 둔 판 설치 > 다시 시작 (일이 진행 중이면 하지 않음)
  Future<void> restart() async {
    if (state?.phase != AppUpdatePhase.downloaded) return;
    if (ref.read(isAppBusyProvider)) return;
    await ref.read(appUpdateSourceProvider)?.install();
  }

  /// 개발 도구: 새 판이 있는 것처럼 안내를 띄움 (스토어 확인·기록 없음)
  void preview({
    bool isRequired = false,
    AppUpdatePhase phase = AppUpdatePhase.offered,
  }) => _show(
    AppUpdateOffer(
      versionLabel: 'preview',
      storePage: _previewStorePage,
      isRequired: isRequired,
    ),
    phase,
  );

  /// 닫아 둔 필수 안내를 다시 띄움 (새 영상을 고를 때)
  void reveal() {
    final AppUpdateState? current = state;
    if (current != null) _show(current.offer, current.phase);
  }

  void _show(
    AppUpdateOffer offer,
    AppUpdatePhase phase, {
    bool isHidden = false,
  }) => state = (offer: offer, phase: phase, isHidden: isHidden);

  /// 이 판을 처음 본 시각 (설치·업데이트 뒤 첫 확인이면 지금으로 기록)
  Future<DateTime> _readInstalledAt(String buildLabel) async {
    final preferences = ref.read(appPreferenceStoreProvider);
    final DateTime? recorded = readUpdateInstalledAt(
      await preferences.readString(installRecordPreferenceKey),
      buildLabel,
    );
    if (recorded != null) return recorded;
    final DateTime now = DateTime.now();
    await preferences.writeString(
      installRecordPreferenceKey,
      toUpdateInstallRecord(buildLabel, now),
    );
    return now;
  }

  Future<bool> _isQuiet(DateTime installedAt) async => isUpdateQuiet(
    postponedAt: await ref
        .read(appPreferenceStoreProvider)
        .readString(postponedAtPreferenceKey),
    installedAt: installedAt,
    now: DateTime.now(),
  );
}
