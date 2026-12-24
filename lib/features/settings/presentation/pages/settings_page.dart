import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/ads/presentation/settings_ad_section.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/pro/application/pro_purchase_controller.dart';
import 'package:ballpen_shot/features/pro/presentation/settings_pro_section.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/trajectory_default_style_page.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/permission_settings_section.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_analysis_section.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_display_section.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_export_section.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_info_section.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_library_panel.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_storage_panel.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_trajectory_section.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 설정 화면: PRO > 내 상태(저장 공간, 보관함) > 궤적 선 > 분석 방식 > 표시 > 영상 저장 > 권한 > 정보
/// 파일을 못 쓰는 웹은 상태·선·저장 구역, 분석을 못 하면 분석 구역 숨김
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isLibrarySupported = ref.watch(isShotLibrarySupportedProvider);
    final List<Widget> sections = <Widget>[
      if (ref.watch(isProOfferedProvider))
        SettingsProSection(
          onPickLines: () => unawaited(openTrajectoryDefaultStylePage(context)),
        ),
      if (isLibrarySupported) const SettingsStoragePanel(),
      if (isLibrarySupported) const SettingsLibraryPanel(),
      if (isLibrarySupported) const SettingsTrajectorySection(),
      if (ref.watch(isAutoTrackSupportedProvider))
        const SettingsAnalysisSection(),
      const SettingsDisplaySection(),
      if (isLibrarySupported) const SettingsExportSection(),
      if (ref.watch(isPermissionSettingsSupportedProvider))
        const PermissionSettingsSection(),
      const SettingsAdSection(),
      const SettingsInfoSection(),
    ];
    return SettingsScreenScaffold(
      title: AppLocalizations.of(context).settingsTitle,
      body: SingleChildScrollView(
        // 마지막 묶음 아래 여백 (스크롤 끝에서 화면 가장자리에 붙지 않게)
        padding: const EdgeInsets.fromLTRB(
          BsSpacing.screenEdge,
          BsSpacing.sm,
          BsSpacing.screenEdge,
          BsSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final (int index, Widget section) in sections.indexed)
              BsRiseIn(delay: BsMotion.staggerStep * index, child: section),
          ],
        ),
      ),
    );
  }
}
