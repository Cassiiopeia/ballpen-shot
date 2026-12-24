import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/ads/application/ad_gateway.dart';
import 'package:ballpen_shot/features/ads/domain/ad_policy.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// "광고" 구역: 광고를 보고 광고 없는 저장 횟수 받기 (PRO는 숨김)
class SettingsAdSection extends ConsumerStatefulWidget {
  const SettingsAdSection({super.key});

  @override
  ConsumerState<SettingsAdSection> createState() => _SettingsAdSectionState();
}

class _SettingsAdSectionState extends ConsumerState<SettingsAdSection> {
  bool _isBusy = false;
  bool _isUnavailable = false;
  bool _isPrivacyOptionsRequired = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkPrivacyOptions());
  }

  Future<void> _checkPrivacyOptions() async {
    final AdGateway gateway = ref.read(adGatewayProvider);
    if (!gateway.isSupported) return;
    // 구매자는 광고 SDK를 건드리지 않음
    await ref.read(featureAccessProvider.notifier).restored;
    if (!mounted || ref.read(featureAccessProvider).isAdFree) return;
    final bool isRequired = await gateway.isPrivacyOptionsRequired();
    if (mounted) setState(() => _isPrivacyOptionsRequired = isRequired);
  }

  Future<void> _watch() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _isUnavailable = false;
    });
    final bool isShown = await ref
        .read(adCoordinatorProvider.notifier)
        .watchOptInAd();
    if (mounted) {
      setState(() {
        _isBusy = false;
        _isUnavailable = !isShown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final bool isAdFree = ref.watch(featureAccessProvider).isAdFree;
    if (isAdFree || !ref.watch(adGatewayProvider).isSupported) {
      return const SizedBox.shrink();
    }
    final int credits = ref.watch(
      adCoordinatorProvider.select((ledger) => ledger.adFreeSaveCredits),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSectionLabel(texts.adSectionTitle),
        BsCardGroup(
          children: <Widget>[
            BsListRow(
              icon: BsRowIcons.rewardedAd,
              title: texts.adRowTitle(AdPolicy.rewardedSaveCredits),
              valueText: _isUnavailable
                  ? texts.adUnavailable
                  : (credits > 0 ? texts.adCreditsLeft(credits) : null),
              onPressed: () => unawaited(_watch()),
            ),
            if (_isPrivacyOptionsRequired)
              BsListRow(
                icon: BsRowIcons.adPrivacy,
                title: texts.adPrivacy,
                onPressed: () =>
                    unawaited(ref.read(adGatewayProvider).showPrivacyOptions()),
              ),
          ],
        ),
      ],
    );
  }
}
