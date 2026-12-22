import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';

/// 광고 자리: saveRewardedInterstitial 저장 대기, returnInterstitial 보관함 복귀, optInRewarded 설정에서 직접 보기
enum AdPlacement { saveRewardedInterstitial, returnInterstitial, optInRewarded }

/// 광고 단위 ID: 스토어 빌드만 실제 ID, 디버그·테스트 빌드는 Google 공개 시험 ID (실제 광고 반복 노출은 계정 정지 사유)
/// 실제 ID는 공개 정보 (APK에 그대로 들어감). AdMob 게시자 pub-2025665624324395
abstract final class AdUnitIds {
  // 스토어 빌드 판정: release 이면서 테스트 빌드가 아님
  static const bool isRealAdBuild = kReleaseMode && !AppBuildFlavor.isTestBuild;

  static const Map<AdPlacement, ({String android, String ios})> _realIds = {
    AdPlacement.saveRewardedInterstitial: (
      android: 'ca-app-pub-2025665624324395/6414175469',
      ios: 'ca-app-pub-2025665624324395/1994061645',
    ),
    AdPlacement.returnInterstitial: (
      android: 'ca-app-pub-2025665624324395/3199332103',
      ios: 'ca-app-pub-2025665624324395/4717950419',
    ),
    AdPlacement.optInRewarded: (
      android: 'ca-app-pub-2025665624324395/2185633337',
      ios: 'ca-app-pub-2025665624324395/3213297059',
    ),
  };

  static const Map<AdPlacement, ({String android, String ios})> _testIds = {
    AdPlacement.saveRewardedInterstitial: (
      android: 'ca-app-pub-3940256099942544/5354046379',
      ios: 'ca-app-pub-3940256099942544/6978759866',
    ),
    AdPlacement.returnInterstitial: (
      android: 'ca-app-pub-3940256099942544/1033173712',
      ios: 'ca-app-pub-3940256099942544/4411468910',
    ),
    AdPlacement.optInRewarded: (
      android: 'ca-app-pub-3940256099942544/5224354917',
      ios: 'ca-app-pub-3940256099942544/1712485313',
    ),
  };

  static String of(AdPlacement placement, {required bool isIos}) {
    final ({String android, String ios}) ids = (isRealAdBuild
        ? _realIds
        : _testIds)[placement]!;
    return isIos ? ids.ios : ids.android;
  }
}
