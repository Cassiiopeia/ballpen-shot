import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/phrase_line_break.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_shot_scene.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';
import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

import '../../application/app_update_controller.dart';
import '../../application/app_update_providers.dart';

/// 새 버전 안내 화면: 코스에서 한 번 치고 선이 남는 장면 > 제목·한 줄 > 업데이트·나중에
/// 뒤로 가기는 "나중에"와 같음
class AppUpdatePage extends ConsumerWidget {
  const AppUpdatePage({super.key});

  // 세로 화면의 남는 하늘까지 선을 올림 (상한, 장면 높이 대비 배율)
  static const double _maximumLineHeightFactor = 3.6;
  static const double _lineHeightFill = 1.4;
  // 장면이 보이는 최소 높이
  static const double _minimumSceneHeight = 180;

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
        backgroundColor: BsColors.courseSky,
        body: SafeArea(
          // 글자를 아주 크게 키우면 장면은 최소 높이를 지키고 글·버튼 칸이 스크롤
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) =>
                Column(
                  children: <Widget>[
                    Expanded(child: _buildScene(ref, texts)),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight - _minimumSceneHeight,
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          children: <Widget>[
                            _buildMessage(texts, phase),
                            Padding(
                              padding: const EdgeInsets.all(
                                BsSpacing.screenEdge,
                              ),
                              child: _buildActions(
                                ref,
                                texts,
                                phase,
                                controller,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
          ),
        ),
      ),
    );
  }

  /// 코스 장면 > 아래 가장자리는 화면 바탕으로 이어지게 흐림
  Widget _buildScene(WidgetRef ref, AppLocalizations texts) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IntroShotScene(
          // 사용자의 선 모양으로, 그린 선이 남게 자동 페이드만 끔
          style: ref
              .watch(newVideoStyleProvider)
              .copyWith(isFadeOutEnabled: false),
          description: texts.appUpdateSceneDescription,
          maximumLineHeightFactor: _maximumLineHeightFactor,
          lineHeightFill: _lineHeightFill,
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: BsSpacing.huge,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[BsColors.transparent, BsColors.courseSky],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMessage(AppLocalizations texts, AppUpdatePhase phase) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BsSpacing.sheetEdge,
        BsSpacing.xl,
        BsSpacing.sheetEdge,
        BsSpacing.sm,
      ),
      child: Column(
        children: <Widget>[
          Text(
            PhraseLineBreak.apply(texts.appUpdateTitle),
            semanticsLabel: texts.appUpdateTitle,
            textAlign: TextAlign.center,
            style: BsTypography.display,
          ),
          const SizedBox(height: BsSpacing.sm),
          Text(
            phase == AppUpdatePhase.downloaded
                ? texts.appUpdateDownloaded
                : texts.appUpdateBody,
            textAlign: TextAlign.center,
            style: BsTypography.sectionTitle.copyWith(
              color: BsColors.textSecondary,
            ),
          ),
        ],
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
