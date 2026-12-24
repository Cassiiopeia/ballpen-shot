import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/settings/application/open_source_licenses_provider.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 오픈소스 라이선스 목록: 패키지 줄 > 본문 화면
class OpenSourceLicensePage extends ConsumerWidget {
  const OpenSourceLicensePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Map<String, List<String>>? licenses = ref
        .watch(openSourceLicensesProvider)
        .value;
    return SettingsScreenScaffold(
      title: AppLocalizations.of(context).licensesTitle,
      body: licenses == null
          ? const Center(child: TrajectoryLoading())
          : ListView(
              padding: const EdgeInsets.all(BsSpacing.screenEdge),
              children: <Widget>[
                BsCardGroup(
                  children: <Widget>[
                    for (final MapEntry<String, List<String>> package
                        in licenses.entries)
                      BsListRow(
                        title: package.key,
                        onPressed: () => Navigator.of(context).push(
                          BsFadeScaleRoute<void>(
                            builder: (BuildContext context) => _LicenseTextPage(
                              packageName: package.key,
                              licenseTexts: package.value,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _LicenseTextPage extends StatelessWidget {
  const _LicenseTextPage({
    required this.packageName,
    required this.licenseTexts,
  });

  final String packageName;
  final List<String> licenseTexts;

  @override
  Widget build(BuildContext context) {
    return SettingsScreenScaffold(
      title: packageName,
      body: ListView(
        padding: const EdgeInsets.all(BsSpacing.screenEdge),
        children: <Widget>[
          for (final String licenseText in licenseTexts)
            Padding(
              padding: const EdgeInsets.only(bottom: BsSpacing.xl),
              child: Text(
                licenseText,
                style: BsTypography.meta.copyWith(
                  color: BsColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
