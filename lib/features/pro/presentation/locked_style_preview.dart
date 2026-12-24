import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/locked_style_preview_provider.dart';

// 미리 보기를 보여 주는 시간: 선이 눈에 들어온 뒤 구매 안내
const Duration lockedStylePreviewDuration = Duration(milliseconds: 1400);

/// 잠긴 선을 누름: 그 자리에서 미리 보기 > PRO 안내 > 원래 선으로 (샀으면 onUnlocked 로 적용)
Future<void> showLockedStylePreview(
  BuildContext context,
  WidgetRef ref, {
  required TrajectoryStyle preview,
  required VoidCallback onUnlocked,
}) async {
  if (ref.read(lockedStylePreviewProvider) != null) return;
  final LockedStylePreviewNotifier notifier = ref.read(
    lockedStylePreviewProvider.notifier,
  );
  notifier.show(preview);
  try {
    await Future<void>.delayed(lockedStylePreviewDuration);
    if (!context.mounted) return;
    await showProOfferSheet(context, ref, isFromLineChoice: true);
    if (context.mounted && ref.read(featureAccessProvider).hasAllLineStyles) {
      onUnlocked();
    }
  } finally {
    // 화면이 닫혔어도 미리 보기는 반드시 끝냄 (성공·실패 공통)
    notifier.clear();
  }
}
