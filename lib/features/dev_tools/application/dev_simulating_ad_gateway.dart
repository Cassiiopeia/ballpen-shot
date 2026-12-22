import 'package:ballpen_shot/core/config/ad_unit_ids.dart';
import 'package:ballpen_shot/features/ads/application/ad_gateway.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';

/// 광고 못 받음 흉내: 켜져 있으면 받아 둔 광고가 없는 것처럼 동작
class DevSimulatingAdGateway implements AdGateway {
  DevSimulatingAdGateway({required this.inner, required this.readSimulation});

  final AdGateway inner;
  final DevSimulation Function() readSimulation;

  bool get _isUnavailable => readSimulation().isAdUnavailableSimulated;

  @override
  bool get isSupported => inner.isSupported;

  @override
  Future<void> preload(AdPlacement placement) async {
    if (!_isUnavailable) await inner.preload(placement);
  }

  @override
  bool isReady(AdPlacement placement) =>
      !_isUnavailable && inner.isReady(placement);

  @override
  Future<AdShowResult> show(AdPlacement placement) async =>
      _isUnavailable ? const AdShowResult() : inner.show(placement);

  @override
  Future<bool> isPrivacyOptionsRequired() => inner.isPrivacyOptionsRequired();

  @override
  Future<void> showPrivacyOptions() => inner.showPrivacyOptions();
}
