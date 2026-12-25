import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/settings/presentation/pages/settings_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 첫 화면의 설정 버튼: 누르면 [onBeforeOpen] 뒤 설정 화면
class HomeSettingsButton extends StatelessWidget {
  const HomeSettingsButton({super.key, required this.onBeforeOpen});

  final VoidCallback onBeforeOpen;

  @override
  Widget build(BuildContext context) {
    return BsIconButton(
      icon: Icons.settings_outlined,
      semanticLabel: AppLocalizations.of(context).settingsTitle,
      isOutlinedCircle: true,
      onPressed: () {
        onBeforeOpen();
        Navigator.of(context).push(
          BsFadeScaleRoute<void>(
            builder: (BuildContext context) => const SettingsPage(),
          ),
        );
      },
    );
  }
}
