import 'dart:async';
import 'dart:io';

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'package:ballpen_shot/core/config/ad_unit_ids.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/ads/application/ad_gateway.dart';

/// google_mobile_ads 구현: 동의(UMP) > iOS 추적 허용 > 초기화 > 자리별 광고 1개씩 보관
class GoogleAdGateway implements AdGateway {
  static const String _logTag = 'ads';
  // 받은 지 이 시간이 지난 광고는 버리고 다시 받음 (만료 1시간)
  static const Duration _adLifetime = Duration(minutes: 55);

  final Map<AdPlacement, ({Ad ad, DateTime loadedAt})> _loaded = {};
  final Set<AdPlacement> _loading = <AdPlacement>{};
  Future<bool>? _preparing;

  @override
  bool get isSupported => true;

  @override
  Future<void> preload(AdPlacement placement) async {
    if (isReady(placement) || _loading.contains(placement)) return;
    _loading.add(placement);
    try {
      if (!await (_preparing ??= _prepare())) {
        _preparing = null;
        return;
      }
      await _load(placement);
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'preload failed : ${placement.name} '
        'reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    } finally {
      _loading.remove(placement);
    }
  }

  @override
  bool isReady(AdPlacement placement) {
    final ({Ad ad, DateTime loadedAt})? entry = _loaded[placement];
    if (entry == null) return false;
    if (DateTime.now().difference(entry.loadedAt) < _adLifetime) return true;
    entry.ad.dispose();
    _loaded.remove(placement);
    return false;
  }

  @override
  Future<AdShowResult> show(AdPlacement placement) async {
    if (!isReady(placement)) return const AdShowResult();
    final Ad ad = _loaded.remove(placement)!.ad;
    final Completer<bool> closed = Completer<bool>();
    bool isRewarded = false;
    void finish(bool isShown) {
      if (!closed.isCompleted) closed.complete(isShown);
    }

    void onReward(AdWithoutView ad, RewardItem reward) => isRewarded = true;
    try {
      switch (ad) {
        case RewardedInterstitialAd():
          ad.fullScreenContentCallback = _callback(finish);
          await ad.show(onUserEarnedReward: onReward);
        case RewardedAd():
          ad.fullScreenContentCallback = _callback(finish);
          await ad.show(onUserEarnedReward: onReward);
        case InterstitialAd():
          ad.fullScreenContentCallback = _callback(finish);
          await ad.show();
        default:
          finish(false);
      }
    } catch (error) {
      AppLogger.warning(
        _logTag,
        'show failed : ${placement.name} '
        'reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
      unawaited(ad.dispose());
      finish(false);
    }
    final bool isShown = await closed.future;
    AppLogger.info(
      _logTag,
      'closed : ${placement.name} shown=$isShown rewarded=$isRewarded',
    );
    return AdShowResult(isShown: isShown, isRewarded: isRewarded);
  }

  @override
  Future<bool> isPrivacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showPrivacyOptions() =>
      ConsentForm.showPrivacyOptionsForm((FormError? error) {
        if (error != null) {
          AppLogger.warning(_logTag, 'privacy options : ${error.errorCode}');
        }
      });

  FullScreenContentCallback<T> _callback<T extends Ad>(
    void Function(bool isShown) finish,
  ) => FullScreenContentCallback<T>(
    onAdDismissedFullScreenContent: (T ad) {
      ad.dispose();
      finish(true);
    },
    onAdFailedToShowFullScreenContent: (T ad, AdError error) {
      AppLogger.warning(_logTag, 'show rejected : ${error.code}');
      ad.dispose();
      finish(false);
    },
  );

  /// 동의 정보 갱신(필요하면 화면) > 요청 가능 확인 > iOS 추적 허용 > SDK 초기화
  Future<bool> _prepare() async {
    final Completer<void> consent = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired((FormError? error) {
        if (error != null) {
          AppLogger.warning(_logTag, 'consent form : ${error.errorCode}');
        }
        if (!consent.isCompleted) consent.complete();
      }),
      (FormError error) {
        AppLogger.warning(_logTag, 'consent update : ${error.errorCode}');
        if (!consent.isCompleted) consent.complete();
      },
    );
    await consent.future;
    if (!await ConsentInformation.instance.canRequestAds()) return false;
    if (Platform.isIOS &&
        await AppTrackingTransparency.trackingAuthorizationStatus ==
            TrackingStatus.notDetermined) {
      await AppTrackingTransparency.requestTrackingAuthorization();
    }
    await MobileAds.instance.initialize();
    return true;
  }

  Future<void> _load(AdPlacement placement) async {
    final String unitId = AdUnitIds.of(placement, isIos: Platform.isIOS);
    final Completer<void> done = Completer<void>();
    void keep(Ad ad) {
      _loaded[placement] = (ad: ad, loadedAt: DateTime.now());
      AppLogger.info(_logTag, 'loaded : ${placement.name}');
      done.complete();
    }

    void drop(LoadAdError error) {
      AppLogger.warning(
        _logTag,
        'load failed : ${placement.name} code=${error.code}',
      );
      done.complete();
    }

    const AdRequest request = AdRequest();
    switch (placement) {
      case AdPlacement.saveRewardedInterstitial:
        await RewardedInterstitialAd.load(
          adUnitId: unitId,
          request: request,
          rewardedInterstitialAdLoadCallback:
              RewardedInterstitialAdLoadCallback(
                onAdLoaded: keep,
                onAdFailedToLoad: drop,
              ),
        );
      case AdPlacement.optInRewarded:
        await RewardedAd.load(
          adUnitId: unitId,
          request: request,
          rewardedAdLoadCallback: RewardedAdLoadCallback(
            onAdLoaded: keep,
            onAdFailedToLoad: drop,
          ),
        );
      case AdPlacement.returnInterstitial:
        await InterstitialAd.load(
          adUnitId: unitId,
          request: request,
          adLoadCallback: InterstitialAdLoadCallback(
            onAdLoaded: keep,
            onAdFailedToLoad: drop,
          ),
        );
    }
    await done.future;
  }
}
