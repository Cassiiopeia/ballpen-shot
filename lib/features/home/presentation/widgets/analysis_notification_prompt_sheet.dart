import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/analysis_notification_prompt.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_permission_prompt_sheet.dart';

/// 분석 완료 알림 권한 시트 (#152): [알림 받기] OS 요청, [나중에] 다시 묻지 않음
abstract final class AnalysisNotificationPromptSheet {
  static const String title = '분석이 끝나면 알려 드릴까요?';
  static const String message = '다른 앱을 써도 분석은 계속돼요';
  static const String acceptLabel = '알림 받기';
  static const String declineLabel = '나중에';

  static Future<void> show(BuildContext context, WidgetRef ref) {
    final AnalysisNotificationPromptNotifier prompt = ref.read(
      analysisNotificationPromptProvider.notifier,
    );
    return showBsPermissionPromptSheet(
      context: context,
      illustration: BsIllustrationKind.analysisNotificationPermission,
      title: title,
      message: message,
      primaryLabel: acceptLabel,
      onPrimaryPressed: () => unawaited(prompt.accept()),
      secondaryLabel: declineLabel,
      onSecondaryPressed: () => unawaited(prompt.decline()),
    );
  }
}
