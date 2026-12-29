import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/trajectory/domain/free_line_style.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/locked_style_preview_provider.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_style_panels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_edge_fade_scroll.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 첫 실행의 내 선 고르기: 고르면 바로 기본 선으로 저장, 잠긴 것은 위 장면에서 미리 보기만
/// 결제 화면은 띄우지 않고, 다음으로 가면 무료 선(투어 + 고른 색)으로 시작
class IntroLinePicker extends ConsumerWidget {
  const IntroLinePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrajectoryStyle shown = ref.watch(newVideoStyleProvider);
    final TrajectoryStyle saved =
        ref.watch(shotLibraryProvider).value?.defaultStyle ??
        unsavedDefaultLineStyle;
    final TrajectoryStyle? preview = ref.watch(lockedStylePreviewProvider);
    final AppLocalizations texts = AppLocalizations.of(context);
    final String title = texts.introPickTitle;
    final LockedStylePreviewNotifier previewNotifier = ref.read(
      lockedStylePreviewProvider.notifier,
    );
    // 넘치는 화면(낮은 폰·큰 글자)은 끝이 흐려져 더 있음이 보임
    return BsEdgeFadeScroll(
      scrollDirection: Axis.vertical,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              KoreanLineBreak.keepWordsWhole(title),
              semanticsLabel: title,
              textAlign: TextAlign.center,
              style: BsTypography.stageTitle,
            ),
          ),
          // 잠긴 선 미리 보기 안내 (자리는 늘 잡아 두어 카드가 밀리지 않음)
          Visibility(
            visible: preview != null,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Semantics(
              liveRegion: true,
              child: Text(
                KoreanLineBreak.keepWordsWhole(texts.introLockedPreviewNote),
                semanticsLabel: texts.introLockedPreviewNote,
                textAlign: TextAlign.center,
                style: BsTypography.caption.copyWith(
                  color: BsColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: BsSpacing.sm),
          TrajectoryStylePanels(
            texts: TrajectoryStylePanelTexts.of(texts),
            shown: preview ?? shown,
            saved: saved,
            hasAllLineStyles: ref.watch(
              featureAccessProvider.select(
                (FeatureAccess access) => access.hasAllLineStyles,
              ),
            ),
            isDetailCollapsible: true,
            canToggleFadeOut: ref.watch(
              featureAccessProvider.select(
                (FeatureAccess access) => access.canToggleFadeOut,
              ),
            ),
            onSave: (TrajectoryStyle changed) {
              previewNotifier.clear();
              ref.read(shotLibraryProvider.notifier).saveDefaultStyle(changed);
            },
            onLocked: previewNotifier.show,
          ),
        ],
      ),
    );
  }
}
