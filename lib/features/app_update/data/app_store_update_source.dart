import '../domain/app_update_offer.dart';
import '../domain/app_update_source.dart';
import '../domain/app_version.dart';
import 'public_json_reader.dart';
import 'release_documents.dart';

// 판 번호를 읽을 스토어 국가 (출시 국가)
const String _storeCountry = 'kr';

/// App Store 공개 조회: 판매 중 버전만 나와 심사·처리 중인 판은 권하지 않음
class AppStoreUpdateSource implements AppUpdateSource {
  const AppStoreUpdateSource({
    required this.documents,
    this.readJson = readPublicJson,
  });

  final ReleaseDocuments documents;
  final PublicJsonReader readJson;

  @override
  Future<AppUpdateOffer?> findOffer(AppUpdateQuery query) async {
    final Object? lookup = await readJson(
      Uri.https('itunes.apple.com', '/lookup', <String, String>{
        'bundleId': query.packageName,
        'country': _storeCountry,
      }),
    );
    final Object? results = lookup is Map ? lookup['results'] : null;
    if (results is! List || results.isEmpty) return null;
    final Object? app = results.first;
    if (app is! Map) return null;
    final Object? version = app['version'];
    final Object? page = app['trackViewUrl'];
    if (version is! String || page is! String) return null;
    if (!isVersionLower(query.installedVersion, version)) return null;
    return AppUpdateOffer(
      versionLabel: version,
      storePage: Uri.parse(page),
      isRequired: await documents.isRequired(
        (policy) => policy.isRequiredForVersion(
          installedVersion: query.installedVersion,
          storeVersion: version,
        ),
      ),
    );
  }

  // iOS 는 앱 안 설치를 허용하지 않음
  @override
  Future<AppUpdateDownload> download() async => AppUpdateDownload.unavailable;

  @override
  Future<void> install() async {}
}
