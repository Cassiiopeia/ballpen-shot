import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/file_size_label_formatter.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/settings/application/app_storage_usage_provider.dart';
import 'package:ballpen_shot/features/library/presentation/pages/recently_deleted_page.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_cleanup_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_usage_bar.dart';
import 'package:ballpen_shot/presentation/design/components/bs_word_text.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 설정 맨 위 판: 저장 공간 합계 + 막대(보관함 영상, 최근 삭제, 임시 파일) > 최근 삭제 줄 > 임시 파일 정리 줄
class SettingsStoragePanel extends ConsumerWidget {
  const SettingsStoragePanel({super.key});

  static const Color _libraryColor = BsColors.textMeta;
  static const Color _trashColor = BsColors.usageTrash;
  static const Color _temporaryColor = BsColors.usageTemporary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final AsyncValue<AppStorageUsage> measured = ref.watch(
      appStorageUsageProvider,
    );
    final AppStorageUsage? usage = measured.value;
    final bool canClear = ref.watch(canClearTemporaryFilesProvider);
    final bool hasTemporaryFiles = (usage?.temporaryBytes ?? 0) > 0;
    final int trashCount = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) =>
            library.value?.trashedShots.length ?? 0,
      ),
    );
    // 잰 결과가 0이고 지운 샷도 없으면 판 전체를 숨김 (재는 중·못 잰 때는 그대로)
    if (usage != null && usage.totalBytes == 0 && trashCount == 0) {
      return const SizedBox.shrink();
    }
    return BsCardGroup(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(BsSpacing.cardInset),
          child: _buildStatus(texts, usage, hasFailed: measured.hasError),
        ),
        if (trashCount > 0)
          BsListRow(
            icon: BsRowIcons.recentlyDeleted,
            title: texts.recentlyDeletedTitle,
            valueText: texts.libraryShotCount(trashCount),
            onPressed: () => unawaited(openRecentlyDeletedPage(context)),
          ),
        // 임시 파일이 없으면 정리 줄을 숨김
        if (hasTemporaryFiles || usage == null)
          BsListRow(
            icon: BsRowIcons.cleanup,
            title: texts.storageCleanup,
            valueText: usage == null
                ? null
                : !canClear
                ? texts.storageBusy
                : null,
            onPressed: hasTemporaryFiles && canClear
                ? () => _onCleanupPressed(context, ref, usage!.temporaryBytes)
                : null,
          ),
      ],
    );
  }

  Widget _buildStatus(
    AppLocalizations texts,
    AppStorageUsage? usage, {
    required bool hasFailed,
  }) {
    final String totalLabel = usage != null
        ? FileSizeLabelFormatter.format(usage.totalBytes)
        : hasFailed
        ? texts.storageUnavailable
        : texts.storageMeasuring;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // 큰 글자에서 한 줄에 못 들어가면 용량이 아래 줄로
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: BsSpacing.md,
          children: <Widget>[
            BsWordText(texts.storageTitle, style: BsTypography.sectionTitle),
            Text(
              totalLabel,
              style: BsTypography.headline.copyWith(
                color: usage == null
                    ? BsColors.textSecondary
                    : BsColors.textPrimary,
              ),
            ),
          ],
        ),
        // 못 잰 때는 비어 있는 막대와 범례를 두지 않음
        if (!hasFailed) ...<Widget>[
          const SizedBox(height: BsSpacing.md),
          BsUsageBar(
            segments: <BsUsageSegment>[
              (amount: usage?.libraryBytes ?? 0, color: _libraryColor),
              (amount: usage?.trashBytes ?? 0, color: _trashColor),
              (amount: usage?.temporaryBytes ?? 0, color: _temporaryColor),
            ],
          ),
          const SizedBox(height: BsSpacing.md),
          Wrap(
            spacing: BsSpacing.lg,
            runSpacing: BsSpacing.xs,
            children: <Widget>[
              _Legend(
                color: _libraryColor,
                label: texts.storageLibraryVideos,
                bytes: usage?.libraryBytes,
              ),
              if ((usage?.trashBytes ?? 0) > 0)
                _Legend(
                  color: _trashColor,
                  label: texts.recentlyDeletedTitle,
                  bytes: usage?.trashBytes,
                ),
              _Legend(
                color: _temporaryColor,
                label: texts.storageTemporaryFiles,
                bytes: usage?.temporaryBytes,
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// 확인 시트 > 지우기 > 다시 재기
  Future<void> _onCleanupPressed(
    BuildContext context,
    WidgetRef ref,
    int temporaryBytes,
  ) async {
    final bool isConfirmed = await showSettingsCleanupSheet(
      context,
      sizeLabel: FileSizeLabelFormatter.format(temporaryBytes),
    );
    // 시트를 보는 동안 분석이 시작됐으면 지우지 않음
    if (!isConfirmed ||
        !context.mounted ||
        !ref.read(canClearTemporaryFilesProvider)) {
      return;
    }
    await ref.read(appStorageScannerProvider).clearTemporaryFiles();
    if (context.mounted) ref.invalidate(appStorageUsageProvider);
  }
}

/// 범례 한 칸: 색 점 + 이름 + 크기
class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.label,
    required this.bytes,
  });

  final Color color;
  final String label;
  final int? bytes;

  @override
  Widget build(BuildContext context) {
    final int? bytes = this.bytes;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox.square(
          dimension: BsSizes.legendDot,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: BsSpacing.sm),
        // 큰 글자·긴 번역에서 판 밖으로 나가지 않게 줄바꿈
        Flexible(
          child: Text(
            bytes == null
                ? label
                : '$label ${FileSizeLabelFormatter.format(bytes)}',
            style: BsTypography.body.copyWith(color: BsColors.textSecondary),
          ),
        ),
      ],
    );
  }
}
