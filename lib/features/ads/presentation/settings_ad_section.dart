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

/// "광고" 구역: 광고를 보고 광고 없는 저장 횟수 받기 (PRO는 숨김)
class SettingsAdSection extends ConsumerStatefulWidget {
  const SettingsAdSection({super.key});

  static const String sectionTitle = '광고';
  static const String rowTitle = '광고 보고 ${AdPolicy.rewardedSaveCredits}번 광고 없이';
  static const String unavailableValue = '지금은 광고가 없어요';
  static const String privacyRowTitle = '광고 개인정보 설정';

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
        const BsSectionLabel(SettingsAdSection.sectionTitle),
        BsCardGroup(
          children: <Widget>[
            BsListRow(
              icon: BsRowIcons.rewardedAd,
              title: SettingsAdSection.rowTitle,
              valueText: _isUnavailable
                  ? SettingsAdSection.unavailableValue
                  : (credits > 0 ? '남은 $credits번' : null),
              onPressed: () => unawaited(_watch()),
            ),
            if (_isPrivacyOptionsRequired)
              BsListRow(
                icon: BsRowIcons.adPrivacy,
                title: SettingsAdSection.privacyRowTitle,
                onPressed: () =>
                    unawaited(ref.read(adGatewayProvider).showPrivacyOptions()),
              ),
          ],
        ),
      ],
    );
  }
}
