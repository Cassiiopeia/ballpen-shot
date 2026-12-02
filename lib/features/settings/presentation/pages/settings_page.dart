import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/feedback_page.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_row.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 설정 화면: 의견 보내기, 디버그 모드, 앱 버전
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  static const String _title = '설정';
  static const String _feedbackLabel = '의견 보내기';
  static const String _appVersionLabel = '앱 버전';
  static const String debugModeLabel = '디버그 모드';

  static const Widget _rowDivider = Divider(
    height: BsSizes.borderWidth,
    thickness: BsSizes.borderWidth,
    color: BsColors.glassBorder,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String appVersion = ref.watch(appVersionProvider).value ?? '';
    final bool isDebugModeEnabled = ref.watch(isDebugModeEnabledProvider);
    return SettingsScreenScaffold(
      title: _title,
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
        children: <Widget>[
          BsGlassPanel(
            radius: BsRadius.lg,
            child: Column(
              children: <Widget>[
                SettingsRow(
                  icon: Icons.mail_outline_rounded,
                  title: _feedbackLabel,
                  onPressed: () => Navigator.of(context).push(
                    BsFadeScaleRoute<void>(
                      builder: (BuildContext context) => const FeedbackPage(),
                    ),
                  ),
                ),
                _rowDivider,
                SettingsRow(
                  icon: Icons.bug_report_outlined,
                  title: debugModeLabel,
                  isToggledOn: isDebugModeEnabled,
                  onPressed: () => ref
                      .read(debugModeProvider.notifier)
                      .setEnabled(isEnabled: !isDebugModeEnabled),
                ),
                _rowDivider,
                SettingsRow(
                  icon: Icons.info_outline_rounded,
                  title: _appVersionLabel,
                  valueText: appVersion,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
