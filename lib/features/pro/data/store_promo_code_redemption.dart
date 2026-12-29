import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/pro/domain/promo_code_redemption.dart';

/// Android: Play 코드 사용 주소, iOS: App Store 코드 사용 시트 (네이티브 채널)
class StorePromoCodeRedemption implements PromoCodeRedemption {
  const StorePromoCodeRedemption({required this.isAndroid});

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.offerCode,
  );
  static const String _presentMethod = 'presentOfferCodeRedeemSheet';
  static const String _playRedeemUrl = 'https://play.google.com/redeem';
  static const String _logTag = 'pro';

  final bool isAndroid;

  @override
  Future<PromoRedeemStart> open({String? code}) async {
    try {
      return await (isAndroid ? _openPlay(code) : _openAppStoreSheet());
    } catch (error) {
      // 오류 글에 주소(코드 포함)가 실릴 수 있어 종류만 남김
      AppLogger.warning(_logTag, 'redeem open threw : ${error.runtimeType}');
      return PromoRedeemStart.failed;
    }
  }

  Future<PromoRedeemStart> _openPlay(String? code) async {
    final Uri url = Uri.parse(_playRedeemUrl).replace(
      queryParameters: code == null ? null : <String, String>{'code': code},
    );
    final bool isLaunched = await launchUrl(
      url,
      mode: LaunchMode.externalApplication,
    );
    return isLaunched ? PromoRedeemStart.opened : PromoRedeemStart.failed;
  }

  Future<PromoRedeemStart> _openAppStoreSheet() async =>
      switch (await _channel.invokeMethod<String>(_presentMethod)) {
        'opened' => PromoRedeemStart.opened,
        'unsupported' => PromoRedeemStart.unsupportedSystem,
        _ => PromoRedeemStart.failed,
      };
}
