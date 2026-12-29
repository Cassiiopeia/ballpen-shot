import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/presentation/design/components/bs_lit_ball_scene.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_stage_layout.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

import '../../application/app_update_controller.dart';
import '../../application/app_update_providers.dart';

/// 새 버전 안내 화면: 빛이 골프공을 훑는 장면 > 제목·한 줄 > 업데이트·나중에
/// 뒤로 가기는 "나중에"와 같음
class AppUpdatePage extends ConsumerWidget {
  const AppUpdatePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(appUpdateProvider, (_, AppUpdateState? update) {
      if (update == null || update.isHidden) Navigator.of(context).pop();
    });
    final AppUpdateState? update = ref.watch(appUpdateProvider);
    final AppUpdateController controller = ref.read(appUpdateProvider.notifier);
    final AppUpdatePhase phase = update?.phase ?? AppUpdatePhase.offered;
    final AppLocalizations texts = AppLocalizations.of(context);
    return PopScope(
      canPop: update == null || update.isHidden,
      onPopInvokedWithResult: (bool didPop, _) {
        if (!didPop) unawaited(controller.postpone());
      },
      child: Scaffold(
        backgroundColor: BsColors.renderStage,
        body: BsStageLayout(
          scene: BsLitBallScene(description: texts.appUpdateSceneDescription),
          title: texts.appUpdateTitle,
          body: phase == AppUpdatePhase.downloaded
              ? texts.appUpdateDownloaded
              : texts.appUpdateBody,
          actions: _buildActions(ref, texts, phase, controller),
        ),
      ),
    );
  }

  /// 받는 중: 진행 글과 흐르는 막대 (Play 가 받은 양을 알려 주지 않음) / 그 밖: 주 버튼 + 나중에
  Widget _buildActions(
    WidgetRef ref,
    AppLocalizations texts,
    AppUpdatePhase phase,
    AppUpdateController controller,
  ) {
    if (phase == AppUpdatePhase.downloading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            texts.appUpdateDownloading,
            textAlign: TextAlign.center,
            style: BsTypography.label,
          ),
          const SizedBox(height: BsSpacing.lg),
          const BsLinearProgress(progress: null, isWaiting: true),
          const SizedBox(height: BsSpacing.huge),
        ],
      );
    }
    final bool isDownloaded = phase == AppUpdatePhase.downloaded;
    // 분석·저장 중에는 다시 시작하지 않음
    final bool isBusy = ref.watch(isAppBusyProvider);
    return Column(
      children: <Widget>[
        BsPillButton(
          label: isDownloaded ? texts.appUpdateRestart : texts.appUpdateButton,
          isPrimary: true,
          isExpanded: true,
          onPressed: isDownloaded
              ? (isBusy ? null : () => unawaited(controller.restart()))
              : () => unawaited(controller.update()),
        ),
        const SizedBox(height: BsSpacing.sm),
        BsPillButton(
          label: texts.appUpdateLater,
          isTextOnly: true,
          isExpanded: true,
          onPressed: () => unawaited(controller.postpone()),
        ),
      ],
    );
  }
}
