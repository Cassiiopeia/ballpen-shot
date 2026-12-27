import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_preset_match.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/trajectory_default_style_page.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/trajectory_style_preview_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// "궤적 선" 구역: 새 영상에 쓰는 선의 미리보기 + 선 모양 줄, 누르면 고르기 화면
class SettingsTrajectorySection extends ConsumerWidget {
  const SettingsTrajectorySection({super.key});

  /// 스타일 > 같은 프리셋 이름 (바꾼 값이 있으면 직접 설정)
  static String toStyleName(
    AppLocalizations texts,
    TrajectoryStyle style, {
    required bool hasAllLineStyles,
  }) {
    final String? presetId = findShownPresetId(
      style,
      hasAllLineStyles: hasAllLineStyles,
    );
    return presetId == null
        ? texts.lineCustomStyle
        : texts.linePresetName(presetId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    void openStylePage() => unawaited(openTrajectoryDefaultStylePage(context));
    final String styleName = toStyleName(
      texts,
      ref.watch(newVideoStyleProvider),
      hasAllLineStyles: ref.watch(
        featureAccessProvider.select(
          (FeatureAccess access) => access.hasAllLineStyles,
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSectionLabel(texts.lineSectionTitle),
        BsPanel(
          radius: BsRadius.cardLarge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              BsPressable(
                semanticLabel: texts.linePreviewLabel,
                pressedScale: BsMotion.surfacePressedScale,
                onPressed: openStylePage,
                child: const Padding(
                  padding: EdgeInsets.only(
                    left: BsSpacing.sm,
                    top: BsSpacing.sm,
                    right: BsSpacing.sm,
                  ),
                  child: TrajectoryStylePreviewCanvas(),
                ),
              ),
              BsListRow(
                icon: BsRowIcons.lineStyle,
                title: texts.defaultStyleTitle,
                valueText: styleName,
                onPressed: openStylePage,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
