import 'dart:async';

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/device_optimization_notifier.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_pill.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 설정 줄: 최적화 결과를 쉬운 말로, 오른쪽 버튼으로 다시 측정 (측정 중에는 진행 표시)
class DeviceTuningRow extends ConsumerWidget {
  const DeviceTuningRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    final DeviceOptimizationState state = ref.watch(deviceOptimizationProvider);
    final bool isRunning = state.status == DeviceOptimizationStatus.running;
    final bool isDone = state.status == DeviceOptimizationStatus.done;
    return BsListRow(
      icon: BsRowIcons.deviceTuning,
      title: texts.tuningTitle,
      description: isRunning
          ? texts.tuningRunning
          : isDone
          ? texts.tuningDone
          : texts.tuningNotYet,
      // 오른쪽: 같은 칸·같은 오른쪽 끝에 진행 표시 또는 다시 최적화 버튼
      trailing: isRunning
          ? _buildTrailingBox(
              BsStatusMark(isDone: false, progress: toTuningProgress(state)),
            )
          : BsPressable(
              semanticLabel: texts.tuningRunAgain,
              onPressed: () {
                unawaited(
                  ref.read(deviceOptimizationProvider.notifier).runAgain(),
                );
              },
              child: _buildTrailingBox(
                const Icon(
                  Icons.refresh_rounded,
                  size: BsSizes.iconSmall,
                  color: BsColors.textSecondary,
                ),
              ),
            ),
    );
  }

  Widget _buildTrailingBox(Widget child) => SizedBox.square(
    dimension: BsSizes.touchTarget,
    child: Align(alignment: Alignment.centerRight, child: child),
  );
}
