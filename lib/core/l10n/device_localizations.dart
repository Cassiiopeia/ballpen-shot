import 'dart:ui';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 화면 밖(네이티브 알림 문구 등) 번역: 화면과 같은 규칙으로 기기 언어 고르기
AppLocalizations lookupDeviceLocalizations() => lookupAppLocalizations(
  basicLocaleListResolution(
    PlatformDispatcher.instance.locales,
    AppLocalizations.supportedLocales,
  ),
);
