import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_tile_preview.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 보관함 모음 판: 샷 수 + 최근 샷 그림 줄, 누르면 보관함(앞 화면)으로
/// 샷이 없으면 자리를 만들지 않음
class SettingsLibraryPanel extends ConsumerWidget {
  const SettingsLibraryPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final ShotLibraryState? library = ref.watch(shotLibraryProvider).value;
    if (library == null || library.shots.isEmpty) {
      return const SizedBox.shrink();
    }
    final int shotCount = library.shots.length;
    return Padding(
      padding: const EdgeInsets.only(top: BsSpacing.md),
      child: BsPressable(
        semanticLabel:
            '${texts.libraryTitle} ${texts.libraryShotCount(shotCount)}',
        pressedScale: BsMotion.surfacePressedScale,
        onPressed: () => Navigator.of(context).maybePop(),
        child: BsPanel(
          padding: const EdgeInsets.all(BsSpacing.cardInset),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Text(texts.libraryTitle, style: BsTypography.sectionTitle),
                  const SizedBox(width: BsSpacing.sm),
                  Text(
                    texts.libraryShotCount(shotCount),
                    style: BsTypography.sectionTitle.copyWith(
                      color: BsColors.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: BsColors.textMeta,
                  ),
                ],
              ),
              const SizedBox(height: BsSpacing.md),
              _buildThumbnails(library),
            ],
          ),
        ),
      ),
    );
  }

  /// 폭에 들어가는 만큼의 최근 샷, 남으면 마지막 칸은 "+N"
  Widget _buildThumbnails(ShotLibraryState library) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int slotCount =
            ((constraints.maxWidth + BsSpacing.sm) /
                    (BsSizes.settingsThumbnail + BsSpacing.sm))
                .floor();
        final bool hasOverflow = library.shots.length > slotCount;
        final List<Shot> visibleShots = library.shots
            .take(hasOverflow ? slotCount - 1 : slotCount)
            .toList();
        return Row(
          children: <Widget>[
            for (final Shot shot in visibleShots) ...<Widget>[
              _Thumbnail(
                child: ShotTilePreview(
                  shot: shot,
                  thumbnailFilePath: library.resolveFilePath(
                    shot.thumbnailRelativePath,
                  ),
                ),
              ),
              const SizedBox(width: BsSpacing.sm),
            ],
            if (hasOverflow)
              _Thumbnail(
                child: Center(
                  child: Text(
                    '+${library.shots.length - visibleShots.length}',
                    style: BsTypography.label.copyWith(
                      color: BsColors.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.inner),
      child: SizedBox.square(
        dimension: BsSizes.settingsThumbnail,
        child: ColoredBox(color: BsColors.raised, child: child),
      ),
    );
  }
}
