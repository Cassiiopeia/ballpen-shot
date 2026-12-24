import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_offer_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';

/// 설정 맨 위 PRO 줄: 무료는 안내 시트, 구매자는 이용 중 표시
class SettingsProSection extends ConsumerWidget {
  const SettingsProSection({super.key, this.onLogoPressed});

  // 구매 완료 화면에서 로고 넣기로 가는 동작
  final VoidCallback? onLogoPressed;

  static const String title = '볼핀샷 PRO';
  static const String ownedValue = '이용 중';
  static const String offerValue = '평생 이용권';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isPro = ref.watch(featureAccessProvider).hasProFeatures;
    // 아래 여백은 이 묶음이 가짐: PRO 가 없는 빌드의 첫 묶음 위치는 그대로
    return Padding(
      padding: const EdgeInsets.only(bottom: BsSpacing.md),
      child: BsCardGroup(
        children: <Widget>[
          BsListRow(
            icon: BsRowIcons.pro,
            title: title,
            valueText: isPro ? ownedValue : offerValue,
            onPressed: () => unawaited(
              showProOfferSheet(context, ref, onLogoPressed: onLogoPressed),
            ),
          ),
        ],
      ),
    );
  }
}
