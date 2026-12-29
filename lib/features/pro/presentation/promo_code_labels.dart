import 'package:ballpen_shot/features/pro/application/promo_code_controller.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 코드 입력 상태 > 안내 문구 (없으면 null)
String? toPromoCodeMessage(AppLocalizations texts, PromoCodeStatus status) =>
    switch (status) {
      PromoCodeStatus.idle ||
      PromoCodeStatus.waiting ||
      PromoCodeStatus.opened => null,
      PromoCodeStatus.checking => texts.proCodeChecking,
      PromoCodeStatus.notApplied => texts.proCodeNotApplied,
      PromoCodeStatus.checkFailed => texts.proNoticeRestoreFailed,
      PromoCodeStatus.unsupportedSystem => texts.proCodeUnsupportedSystem,
      PromoCodeStatus.openFailed => texts.proCodeOpenFailed,
    };
