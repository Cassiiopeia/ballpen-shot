import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/ad_unit_ids.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/ads/domain/ad_ledger.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_toggle_row.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';

/// 광고·등급 시험: PRO 흉내, 못 받음, 시험 광고 바로 띄우기, 저장 횟수 지정, 상태 복사
/// 메모리 흉내만 바꿈 (구매 저장값은 건드리지 않음). 식별자 dev.ads.*
class DevAdsSection extends ConsumerStatefulWidget {
  const DevAdsSection({super.key});

  @override
  ConsumerState<DevAdsSection> createState() => _DevAdsSectionState();
}

class _DevAdsSectionState extends ConsumerState<DevAdsSection> {
  String? _message;

  Future<void> _showNow(AdPlacement placement) async {
    setState(() => _message = '광고 받는 중');
    final bool isShown = await ref
        .read(adCoordinatorProvider.notifier)
        .showNow(placement);
    if (mounted) setState(() => _message = isShown ? '닫힘' : '광고를 못 받았어요');
  }

  Future<void> _setLedger(AdLedger ledger, String message) async {
    await ref.read(adCoordinatorProvider.notifier).resetLedger(ledger);
    if (mounted) setState(() => _message = message);
  }

  Future<void> _copyState() async {
    final String text = jsonEncode(<String, Object?>{
      'tier': ref.read(featureAccessProvider).tier.name,
      'isRealAdBuild': AdUnitIds.isRealAdBuild,
      'ledger': ref.read(adCoordinatorProvider).toJson(),
    });
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _message = text);
  }

  Widget _action(String id, String label, Future<void> Function() onPressed) =>
      Semantics(
        identifier: id,
        child: BsPillButton(
          label: label,
          isExpanded: true,
          onPressed: () => unawaited(onPressed()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final DevSimulation simulation = ref.watch(devSimulationProvider);
    final bool isPro = ref.watch(featureAccessProvider).isAdFree;
    return DevToolsSection(
      title: '광고',
      children: <Widget>[
        Semantics(
          identifier: 'dev.ads.pro',
          child: DevToggleRow(
            label: 'PRO 흉내 (광고 없음)',
            isOn: isPro,
            onChanged: (bool isOn) => ref
                .read(featureAccessProvider.notifier)
                .simulate(isOn ? AppTier.pro : null),
          ),
        ),
        Semantics(
          identifier: 'dev.ads.unavailable',
          child: DevToggleRow(
            label: '광고 못 받음',
            isOn: simulation.isAdUnavailableSimulated,
            onChanged: (bool isOn) => ref
                .read(devSimulationProvider.notifier)
                .update(
                  (DevSimulation current) =>
                      current.copyWith(isAdUnavailableSimulated: isOn),
                ),
          ),
        ),
        _action(
          'dev.ads.show.save',
          '저장 대기 광고 띄우기',
          () => _showNow(AdPlacement.saveRewardedInterstitial),
        ),
        _action(
          'dev.ads.show.return',
          '복귀 전면 광고 띄우기',
          () => _showNow(AdPlacement.returnInterstitial),
        ),
        _action(
          'dev.ads.show.optin',
          '보상형 광고 띄우기',
          () => _showNow(AdPlacement.optInRewarded),
        ),
        _action(
          'dev.ads.saved',
          '저장 1번 한 상태로 (다음 저장에 광고)',
          () => _setLedger(
            const AdLedger(completedSaveCount: 1),
            '다음 저장에 광고를 권해요',
          ),
        ),
        _action(
          'dev.ads.reset',
          '광고 기록 초기화',
          () => _setLedger(const AdLedger(), '첫 실행 상태 (첫 저장은 광고 없음)'),
        ),
        _action('dev.ads.copy', '광고 상태 복사', _copyState),
        DevToolsMessageLine(message: _message),
      ],
    );
  }
}
