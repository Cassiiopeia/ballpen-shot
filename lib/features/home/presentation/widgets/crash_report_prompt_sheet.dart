import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/crash_report_prompt.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_permission_prompt_sheet.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 크래시 보고 시트: [보고서 보내기] 의견 보내기 화면 열기, [보내지 않기] 같은 종료는 다시 묻지 않음
abstract final class CrashReportPromptSheet {
  /// 시트를 띄우고 [보고서 보내기]를 고르면 onAccepted 실행 (닫기·바깥 탭은 아무 동작 없음)
  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    required Future<void> Function() onAccepted,
  }) {
    final CrashReportPromptNotifier prompt = ref.read(
      crashReportPromptProvider.notifier,
    );
    final AppLocalizations texts = AppLocalizations.of(context);
    return showBsPermissionPromptSheet(
      context: context,
      visual: const BsIllustration(
        kind: BsIllustrationKind.taskFailed,
        size: BsSizes.sheetIllustration,
      ),
      title: texts.homeCrashPromptTitle,
      primaryLabel: texts.homeCrashPromptAccept,
      onPrimaryPressed: () {
        unawaited(prompt.accept(onAccepted));
      },
      secondaryLabel: texts.homeCrashPromptDecline,
      onSecondaryPressed: () => unawaited(prompt.decline()),
    );
  }
}
