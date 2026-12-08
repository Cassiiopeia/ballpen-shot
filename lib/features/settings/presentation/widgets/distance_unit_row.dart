import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 설정 거리 단위 줄: 제목 줄 + 아래 미터·야드 (편집 기록 탭 단위와 같은 값)
class DistanceUnitRow extends ConsumerWidget {
  const DistanceUnitRow({super.key});

  static const String _title = '거리 단위';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const BsListRow(icon: Icons.straighten_rounded, title: _title),
        Padding(
          padding: const EdgeInsets.only(
            left: BsSpacing.cardInset,
            right: BsSpacing.cardInset,
            bottom: BsSpacing.lg,
          ),
          child: BsSegmentedControl<DistanceUnit>(
            options: <BsSegmentOption<DistanceUnit>>[
              for (final DistanceUnit unit in DistanceUnit.values)
                BsSegmentOption<DistanceUnit>(
                  label: ShotMarkerTexts.toUnitLabel(unit),
                  value: unit,
                ),
            ],
            selectedValue: ref.watch(distanceUnitProvider),
            onChanged: ref.read(distanceUnitProvider.notifier).selectUnit,
          ),
        ),
      ],
    );
  }
}
