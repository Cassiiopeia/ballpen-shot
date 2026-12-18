import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/home/application/crash_report_prompt.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/crash_report_prompt_sheet.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/feedback_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';

/// 크래시 보고 연결 (#491): 직전 실행이 크래시로 끝났으면 홈이 열릴 때 시트 한 번, 보내기를 고르면 의견 보내기 화면
/// 홈 화면 아래에 두어 편집 화면 위에서도 시트가 뜸 (루트 Navigator)
class CrashReportPromptHost extends ConsumerWidget {
  const CrashReportPromptHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<CrashReportPromptState>(crashReportPromptProvider, (
      _,
      CrashReportPromptState promptState,
    ) {
      if (promptState != CrashReportPromptState.requested) return;
      ref.read(crashReportPromptProvider.notifier).markShown();
      unawaited(
        CrashReportPromptSheet.show(
          context,
          ref,
          onAccepted: () {
            if (!context.mounted) return;
            unawaited(
              Navigator.of(context).push(
                BsFadeScaleRoute<void>(
                  builder: (BuildContext context) => const FeedbackPage(),
                ),
              ),
            );
          },
        ),
      );
    });
    return child;
  }
}
