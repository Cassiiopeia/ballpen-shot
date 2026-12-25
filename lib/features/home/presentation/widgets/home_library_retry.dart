import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 시작 화면의 보관함 읽기 실패 안내 + 다시 시도 (저장한 샷이 사라진 것처럼 보이지 않게, 실패가 아니면 높이 0)
class HomeLibraryRetry extends ConsumerWidget {
  const HomeLibraryRetry({super.key, required this.child});

  // 안내 아래에 놓는 시작 화면 주 버튼
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool hasReadFailed =
        ref.watch(isShotLibrarySupportedProvider) &&
        ref.watch(
          shotLibraryProvider.select(
            (AsyncValue<ShotLibraryState> library) =>
                library.hasError && library.value == null,
          ),
        );
    final AppLocalizations texts = AppLocalizations.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (hasReadFailed) ...<Widget>[
          Text(
            texts.homeLibraryReadFailed,
            style: BsTypography.label.copyWith(color: BsColors.danger),
          ),
          const SizedBox(height: BsSpacing.sm),
          BsPillButton(
            label: texts.commonRetry,
            icon: Icons.refresh_rounded,
            onPressed: () => ref.invalidate(shotLibraryProvider),
          ),
          const SizedBox(height: BsSpacing.floatingStackGap),
        ],
        child,
      ],
    );
  }
}
