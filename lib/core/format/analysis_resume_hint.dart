import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 메모리 대기 중 다음 행동 한 줄: 진행 카드·분석 목록·편집 화면·진행 알림이 같이 씀
abstract final class AnalysisResumeHint {
  /// Android 는 다른 앱을 닫으면 여유가 늘고, iOS 는 앱마다 한도가 따로라 기다림 안내
  static String toLine(AppLocalizations texts) =>
      defaultTargetPlatform == TargetPlatform.android
      ? texts.analysisStatusResumeLineCloseApps
      : texts.analysisStatusResumeLine;
}
