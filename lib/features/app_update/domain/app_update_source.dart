import 'app_update_offer.dart';

/// 조회 조건: 설치한 버전과 빌드 번호, 앱 언어(ko·en·ja), 앱 식별자
typedef AppUpdateQuery = ({
  String installedVersion,
  int? installedVersionCode,
  String languageCode,
  String packageName,
});

/// 앱 안에서 받기의 결과: downloaded 다 받음(다시 시작 대기), declined 사용자가 취소, unavailable 스토어로 넘김
enum AppUpdateDownload { downloaded, declined, unavailable }

/// 스토어별 새 판 확인·받기. 확인 실패·새 판 없음은 null, 예외를 던지지 않음
abstract interface class AppUpdateSource {
  Future<AppUpdateOffer?> findOffer(AppUpdateQuery query);

  /// 앱 안에서 내려받기 (앱 안 설치가 없는 스토어는 unavailable)
  Future<AppUpdateDownload> download();

  /// 받아 둔 판 설치 > 앱 다시 시작
  Future<void> install();
}
