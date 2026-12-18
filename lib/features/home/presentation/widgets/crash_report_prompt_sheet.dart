import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/crash_report_prompt.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_permission_prompt_sheet.dart';

/// 크래시 보고 시트 (#491): [보고서 보내기] 의견 보내기 화면 열기, [보내지 않기] 같은 종료는 다시 묻지 않음
abstract final class CrashReportPromptSheet {
  static const String title = '앱이 갑자기 꺼졌어요. 보고서를 보낼까요?';
  static const String acceptLabel = '보고서 보내기';
  static const String declineLabel = '보내지 않기';

  /// 시트를 띄우고 [보고서 보내기]를 고르면 onAccepted 실행 (닫기·바깥 탭은 아무 동작 없음)
  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    required VoidCallback onAccepted,
  }) {
    final CrashReportPromptNotifier prompt = ref.read(
      crashReportPromptProvider.notifier,
    );
    return showBsPermissionPromptSheet(
      context: context,
      illustration: BsIllustrationKind.taskFailed,
      title: title,
      primaryLabel: acceptLabel,
      onPrimaryPressed: () {
        unawaited(prompt.accept().whenComplete(onAccepted));
      },
      secondaryLabel: declineLabel,
      onSecondaryPressed: () => unawaited(prompt.decline()),
    );
  }
}
