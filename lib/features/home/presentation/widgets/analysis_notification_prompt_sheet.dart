import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/analysis_notification_prompt.dart';
import 'package:ballpen_shot/presentation/design/components/bs_ball_light_scene.dart';
import 'package:ballpen_shot/presentation/design/components/bs_permission_prompt_sheet.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 완료 알림 권한 시트 (#152): [알림 받기] OS 요청, [나중에] 다시 묻지 않음
abstract final class AnalysisNotificationPromptSheet {
  static Future<void> show(BuildContext context, WidgetRef ref) {
    final AnalysisNotificationPromptNotifier prompt = ref.read(
      analysisNotificationPromptProvider.notifier,
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return showBsPermissionPromptSheet(
      context: context,
      visual: const SizedBox(
        height: BsSizes.sheetBallScene,
        child: BsBallLightScene(),
      ),
      title: texts.homeNotificationPromptTitle,
      primaryLabel: texts.homeNotificationPromptAccept,
      onPrimaryPressed: () => unawaited(prompt.accept()),
      secondaryLabel: texts.homeNotificationPromptDecline,
      onSecondaryPressed: () => unawaited(prompt.decline()),
    );
  }
}
