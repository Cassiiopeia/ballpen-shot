import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/feedback_page.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/analysis_accuracy_mode_row.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/permission_settings_section.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_row.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// 설정 화면: 분석 방식(학습 모델 빌드만), 의견 보내기, 앱 버전, 권한 묶음(웹 제외)
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  static const String _title = '설정';
  static const String _feedbackLabel = BsLabels.sendFeedback;
  static const String _appVersionLabel = '앱 버전';

  static const Widget _rowDivider = Divider(
    height: BsSizes.borderWidth,
    thickness: BsSizes.borderWidth,
    color: BsColors.separatorLine,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String appVersion = ref.watch(appVersionProvider).value ?? '';
    final bool isPermissionSettingsSupported = ref.watch(
      isPermissionSettingsSupportedProvider,
    );
    final bool isBallModelEnabled = ref.watch(isBallModelEnabledProvider);
    return SettingsScreenScaffold(
      title: _title,
      body: ListView(
        // 마지막 묶음 아래 여백 (스크롤 끝에서 화면 가장자리에 붙지 않게)
        padding: const EdgeInsets.only(
          left: BsSpacing.screenEdge,
          right: BsSpacing.screenEdge,
          bottom: BsSpacing.xl,
        ),
        children: <Widget>[
          BsPanel(
            radius: BsRadius.lg,
            child: Column(
              children: <Widget>[
                // 학습 모델 경로가 켜진 빌드에서만 의미 있는 선택
                if (isBallModelEnabled) ...<Widget>[
                  const AnalysisAccuracyModeRow(),
                  _rowDivider,
                ],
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
                  icon: Icons.info_outline_rounded,
                  title: _appVersionLabel,
                  valueText: appVersion,
                ),
              ],
            ),
          ),
          if (isPermissionSettingsSupported) const PermissionSettingsSection(),
        ],
      ),
    );
  }
}
