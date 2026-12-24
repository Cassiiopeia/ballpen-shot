import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/trajectory_default_style_page.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/trajectory_style_preview_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';

/// "궤적 선" 구역: 새 영상에 쓰는 선의 미리보기 + 선 모양 줄, 누르면 고르기 화면
class SettingsTrajectorySection extends ConsumerWidget {
  const SettingsTrajectorySection({super.key});

  static const String sectionTitle = '궤적 선';
  static const String rowTitle = '새 영상의 선';
  static const String customStyleName = '직접 설정';

  /// 스타일 > 같은 프리셋 이름 (바꾼 값이 있으면 직접 설정)
  static String toStyleName(TrajectoryStyle style) =>
      trajectoryPresets
          .where((TrajectoryPreset preset) => preset.isSameLook(style))
          .firstOrNull
          ?.name ??
      customStyleName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openStylePage() => Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        builder: (BuildContext context) => const TrajectoryDefaultStylePage(),
      ),
    );
    final String styleName = toStyleName(ref.watch(newVideoStyleProvider));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsSectionLabel(sectionTitle),
        BsPanel(
          radius: BsRadius.cardLarge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              BsPressable(
                semanticLabel: '$rowTitle 미리보기',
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
                title: rowTitle,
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
