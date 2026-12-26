import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/presentation/pages/recently_deleted_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 저장 공간이 모자랄 때의 "최근 삭제 비우기" 버튼 (지운 샷이 없으면 자리 없음)
class RecentlyDeletedShortcut extends ConsumerWidget {
  const RecentlyDeletedShortcut({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool hasTrashedShots = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) =>
            library.value?.trashedShots.isNotEmpty ?? false,
      ),
    );
    if (!hasTrashedShots) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: BsPillButton(
        label: AppLocalizations.of(context).recentlyDeletedShortcut,
        isExpanded: true,
        onPressed: () => unawaited(openRecentlyDeletedPage(context)),
      ),
    );
  }
}
