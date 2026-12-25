import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/new_shot_mirror_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/components/bs_switch.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// "표시" 구역: 새 영상 좌우 반전, 거리 단위 (편집 기록 탭의 단위와 같은 값)
class SettingsDisplaySection extends ConsumerWidget {
  const SettingsDisplaySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final bool isMirrored = ref.watch(newShotMirrorProvider).isMirrored;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsSectionLabel(texts.displaySection),
        BsCardGroup(
          children: <Widget>[
            BsListRow(
              icon: BsRowIcons.mirror,
              title: texts.displayMirror,
              trailing: BsSwitch(isOn: isMirrored),
              isToggledOn: isMirrored,
              haptic: BsHaptics.light,
              onPressed: () => ref
                  .read(newShotMirrorProvider.notifier)
                  .setIsMirrored(isMirrored: !isMirrored),
            ),
            BsListRow(
              icon: BsRowIcons.distanceUnit,
              title: texts.displayDistanceUnit,
              trailing: SizedBox(
                width: BsSizes.rowSegmentWidth,
                child: BsSegmentedControl<DistanceUnit>(
                  options: <BsSegmentOption<DistanceUnit>>[
                    for (final DistanceUnit unit in DistanceUnit.values)
                      BsSegmentOption<DistanceUnit>(
                        label: switch (unit) {
                          DistanceUnit.meter => texts.unitMeter,
                          DistanceUnit.yard => texts.unitYard,
                        },
                        value: unit,
                      ),
                  ],
                  selectedValue: ref.watch(distanceUnitProvider),
                  onChanged: ref.read(distanceUnitProvider.notifier).selectUnit,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
