import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/library_notice_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/trashed_shot.dart';
import 'package:ballpen_shot/features/library/presentation/shot_date_labels.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_empty_state.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_illustration.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_top_bar.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 최근 삭제 화면 열기
Future<void> openRecentlyDeletedPage(BuildContext context) =>
    Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        builder: (BuildContext context) => const RecentlyDeletedPage(),
      ),
    );

/// 최근 삭제: 지운 샷 줄(그림·날짜·남은 일수) > 되살리기 / 바로 지우기, 아래 모두 비우기
/// 되돌릴 수 없는 두 동작만 확인 창
class RecentlyDeletedPage extends ConsumerWidget {
  const RecentlyDeletedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final ShotLibraryState? library = ref.watch(shotLibraryProvider).value;
    final List<TrashedShot> trashedShots =
        library?.trashedShots ?? const <TrashedShot>[];
    // 지우기 실패 알림: 뒤 화면의 알림 층은 가려져 이 화면에서도 보임
    final bool isDeleteFailed = ref.watch(
      libraryNoticeProvider.select(
        (LibraryNotice? notice) =>
            notice?.kind == LibraryNoticeKind.deleteFailed,
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BsTopBar(title: texts.recentlyDeletedTitle),
            Expanded(child: _buildBody(context, ref, library, trashedShots)),
            if (isDeleteFailed)
              Center(
                child: BsNoticeToast(message: texts.libraryNoticeDeleteFailed),
              ),
            if (trashedShots.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(BsSpacing.screenEdge),
                child: BsPillButton(
                  label: texts.recentlyDeletedEmptyAll,
                  isDestructive: true,
                  isExpanded: true,
                  onPressed: () =>
                      _confirmEmpty(context, ref, trashedShots.length),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    ShotLibraryState? library,
    List<TrashedShot> trashedShots,
  ) {
    final AppLocalizations texts = AppLocalizations.of(context);
    if (library == null || trashedShots.isEmpty) {
      return Center(
        child: BsEmptyState(
          illustration: BsIllustrationKind.analysisSearching,
          title: texts.recentlyDeletedEmpty,
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      // 첫 칸은 보관 기간 안내
      itemCount: trashedShots.length + 1,
      separatorBuilder: (BuildContext context, int index) =>
          const SizedBox(height: BsSpacing.md),
      itemBuilder: (BuildContext context, int index) => index == 0
          ? BsWordText(
              texts.recentlyDeletedNote,
              style: BsTypography.body.copyWith(color: BsColors.textSecondary),
            )
          : _buildCard(context, ref, library, trashedShots[index - 1]),
    );
  }

  Widget _buildCard(
    BuildContext context,
    WidgetRef ref,
    ShotLibraryState library,
    TrashedShot trashed,
  ) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final int remainingDays = trashed.countRemainingDays(DateTime.now());
    final Set<String> shotIds = <String>{trashed.shot.id};
    return BsPanel(
      key: ValueKey<String>(trashed.shot.id),
      padding: const EdgeInsets.all(BsSpacing.cardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(BsRadius.inner),
                child: SizedBox.square(
                  dimension: BsSizes.settingsThumbnail,
                  child: ColoredBox(
                    color: BsColors.raised,
                    child: ShotTilePreview(
                      shot: trashed.shot,
                      thumbnailFilePath: library.resolveFilePath(
                        trashed.shot.thumbnailRelativePath,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: BsSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    BsWordText(
                      ShotDateLabels.formatDateTime(
                        texts,
                        trashed.shot.createdAt,
                      ),
                      style: BsTypography.label,
                    ),
                    const SizedBox(height: BsSpacing.xs),
                    BsWordText(
                      remainingDays > 0
                          ? texts.recentlyDeletedDaysLeft(remainingDays)
                          : texts.recentlyDeletedSoon,
                      style: BsTypography.body.copyWith(
                        color: BsColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: BsSpacing.md),
          // 큰 글자에서 한 줄에 못 들어가면 아래 줄로
          Wrap(
            alignment: WrapAlignment.end,
            spacing: BsSpacing.sm,
            runSpacing: BsSpacing.sm,
            children: <Widget>[
              BsPillButton(
                label: texts.recentlyDeletedRemove,
                isDestructive: true,
                isCompact: true,
                onPressed: () => _confirmPurge(context, ref, shotIds),
              ),
              BsPillButton(
                label: texts.recentlyDeletedRestore,
                isPrimary: true,
                isCompact: true,
                onPressed: () => ref
                    .read(shotLibraryProvider.notifier)
                    .restoreShots(shotIds),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmPurge(
    BuildContext context,
    WidgetRef ref,
    Set<String> shotIds,
  ) async {
    final AppLocalizations texts = AppLocalizations.of(context);
    final ShotLibraryNotifier library = ref.read(shotLibraryProvider.notifier);
    final bool isConfirmed = await showBsConfirmDialog(
      context: context,
      title: texts.recentlyDeletedRemoveQuestion,
      message: texts.recentlyDeletedIrreversible,
      confirmLabel: texts.recentlyDeletedRemove,
      cancelLabel: texts.commonCancel,
      isDestructive: true,
    );
    if (isConfirmed) await library.purgeShots(shotIds);
  }

  Future<void> _confirmEmpty(
    BuildContext context,
    WidgetRef ref,
    int shotCount,
  ) async {
    final AppLocalizations texts = AppLocalizations.of(context);
    final ShotLibraryNotifier library = ref.read(shotLibraryProvider.notifier);
    final bool isConfirmed = await showBsConfirmDialog(
      context: context,
      title: texts.recentlyDeletedEmptyQuestion(shotCount),
      message: texts.recentlyDeletedIrreversible,
      confirmLabel: texts.recentlyDeletedEmptyAll,
      cancelLabel: texts.commonCancel,
      isDestructive: true,
    );
    if (isConfirmed) await library.emptyTrash();
  }
}
