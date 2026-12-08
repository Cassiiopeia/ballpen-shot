import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/app_config.dart';
import 'package:ballpen_shot/features/settings/application/diagnostic_report_provider.dart';
import 'package:ballpen_shot/features/settings/application/external_link_opener.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/feedback_page.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/open_source_license_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';

/// "정보" 구역: 의견 보내기, 개인정보처리방침, 오픈소스 라이선스, 앱 버전
class SettingsInfoSection extends ConsumerWidget {
  const SettingsInfoSection({super.key});

  static const String sectionTitle = '정보';
  static const String privacyPolicyTitle = '개인정보처리방침';
  static const String appVersionTitle = '앱 버전';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openPage(Widget page) => Navigator.of(
      context,
    ).push(BsFadeScaleRoute<void>(builder: (BuildContext context) => page));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsSectionLabel(sectionTitle),
        BsCardGroup(
          children: <Widget>[
            BsListRow(
              icon: Icons.mail_outline_rounded,
              title: BsLabels.sendFeedback,
              onPressed: () => openPage(const FeedbackPage()),
            ),
            BsListRow(
              icon: Icons.shield_outlined,
              title: privacyPolicyTitle,
              onPressed: () => unawaited(
                ref.read(externalLinkOpenerProvider)(
                  Uri.parse(AppConfig.privacyPolicyUrl),
                ),
              ),
            ),
            BsListRow(
              icon: Icons.description_outlined,
              title: OpenSourceLicensePage.title,
              onPressed: () => openPage(const OpenSourceLicensePage()),
            ),
            BsListRow(
              icon: Icons.info_outline_rounded,
              title: appVersionTitle,
              valueText: ref.watch(appVersionProvider).value ?? '',
            ),
          ],
        ),
      ],
    );
  }
}
