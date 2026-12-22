import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/ads/domain/ad_policy.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_headline.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 저장 대기 광고: 안내(보상·건너뛰기) > 광고 > 끝. 저장은 뒤에서 계속 진행되고 이 Future가 끝나야 결과를 전달
/// 광고를 못 받았거나 건너뛰면 바로 끝남
Future<void> runSaveAdBreak(BuildContext context, WidgetRef ref) async {
  final AdCoordinator coordinator = ref.read(adCoordinatorProvider.notifier);
  if (!await coordinator.takeSaveAdOffer() || !context.mounted) return;
  final bool? isAccepted = await showBsBottomSheet<bool>(
    context: context,
    builder: (BuildContext sheetContext) => const SaveAdIntroSheet(),
  );
  if (isAccepted ?? false) await coordinator.showSaveAd();
}

/// 보상형 전면 광고 안내: 보상을 알리고 건너뛸 수 있게, 시간이 지나면 광고 시작 (AdMob 정책)
class SaveAdIntroSheet extends StatefulWidget {
  const SaveAdIntroSheet({super.key});

  static const String title = '저장하는 동안 광고를 볼게요';
  static const String reward =
      '끝까지 보면 다음 저장 ${AdPolicy.rewardedSaveCredits}번은 광고 없이';
  static const String watchLabel = '광고 보기';
  static const String skipLabel = '건너뛰기';
  // 자동 시작까지 남은 초
  static const int countdownSeconds = 5;

  @override
  State<SaveAdIntroSheet> createState() => _SaveAdIntroSheetState();
}

class _SaveAdIntroSheetState extends State<SaveAdIntroSheet> {
  Timer? _timer;
  int _secondsLeft = SaveAdIntroSheet.countdownSeconds;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsLeft > 1) {
        setState(() => _secondsLeft--);
      } else {
        _close(isAccepted: true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _close({required bool isAccepted}) {
    _timer?.cancel();
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (route?.isCurrent ?? false) Navigator.of(context).pop(isAccepted);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsHeadline(SaveAdIntroSheet.title),
        const SizedBox(height: BsSpacing.sm),
        Text(
          SaveAdIntroSheet.reward,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
        const SizedBox(height: BsSpacing.xl),
        BsPillButton(
          label: '${SaveAdIntroSheet.watchLabel} $_secondsLeft',
          isExpanded: true,
          isPrimary: true,
          onPressed: () => _close(isAccepted: true),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: SaveAdIntroSheet.skipLabel,
          isExpanded: true,
          onPressed: () => _close(isAccepted: false),
        ),
      ],
    );
  }
}
