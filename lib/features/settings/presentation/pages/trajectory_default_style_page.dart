import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/trajectory/domain/free_line_style.dart';
import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/application/shot_line_request_provider.dart';
import 'package:ballpen_shot/features/library/domain/shot_line_change.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/pro/presentation/locked_style_preview.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_screen_scaffold.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/trajectory_style_preview_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/features/trajectory/presentation/pickers/trajectory_style_panels.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 새 영상의 선 고르기 화면 열기 (설정 선 묶음, PRO 구매 직후가 같이 씀)
Future<void> openTrajectoryDefaultStylePage(BuildContext context) =>
    Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        builder: (BuildContext context) => const TrajectoryDefaultStylePage(),
      ),
    );

/// 새 영상의 선 고르기: 위 미리보기(고정) + 아래 프리셋·색·두께·꼬리·자동 페이드·기존 샷에도 적용, 누르면 바로 저장
/// 편집 화면 "기본값으로 사용"과 같은 값
class TrajectoryDefaultStylePage extends ConsumerWidget {
  const TrajectoryDefaultStylePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations texts = AppLocalizations.of(context);
    // 화면에 보이는 값 (무료는 투어 + 고른 색)
    final TrajectoryStyle shown = ref.watch(newVideoStyleProvider);
    // 저장하는 값 (무료에서 색만 바꿔도 저장해 둔 모양은 남음)
    final TrajectoryStyle saved =
        ref.watch(shotLibraryProvider).value?.defaultStyle ??
        unsavedDefaultLineStyle;
    final bool hasShots = ref.watch(
      shotLibraryProvider.select(
        (AsyncValue<ShotLibraryState> library) =>
            library.value?.shots.isNotEmpty ?? false,
      ),
    );
    final bool hasAllLineStyles = ref.watch(
      featureAccessProvider.select(
        (FeatureAccess access) => access.hasAllLineStyles,
      ),
    );
    void save(TrajectoryStyle changed) =>
        ref.read(shotLibraryProvider.notifier).saveDefaultStyle(changed);
    void previewLocked(TrajectoryStyle changed) => unawaited(
      showLockedStylePreview(
        context,
        ref,
        preview: changed,
        onUnlocked: () => save(changed),
      ),
    );
    return SettingsScreenScaffold(
      title: texts.defaultStyleTitle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: BsSpacing.screenEdge),
            child: TrajectoryStylePreviewCanvas(),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(BsSpacing.screenEdge),
              children: <Widget>[
                TrajectoryStylePanels(
                  texts: TrajectoryStylePanelTexts.of(texts),
                  shown: shown,
                  saved: saved,
                  hasAllLineStyles: hasAllLineStyles,
                  canToggleFadeOut: ref.watch(
                    featureAccessProvider.select(
                      (FeatureAccess access) => access.canToggleFadeOut,
                    ),
                  ),
                  onSave: save,
                  onLocked: previewLocked,
                ),
                if (hasShots) ...<Widget>[
                  const SizedBox(height: BsSpacing.md),
                  BsPanel(
                    child: BsListRow(
                      title: texts.defaultStyleApplyToShots,
                      onPressed: () => _onApplyToShotsPressed(context, ref),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 저장한 새 영상의 선을 보관함 선택 모드로 넘김 (무료는 색만) > 설정을 닫음
  void _onApplyToShotsPressed(BuildContext context, WidgetRef ref) {
    final TrajectoryStyle saved = ref.read(newVideoStyleProvider);
    final TrajectoryPreset? preset = trajectoryPresets
        .where((TrajectoryPreset preset) => preset.isSameLook(saved))
        .firstOrNull;
    ref
        .read(shotLineRequestProvider.notifier)
        .request(
          ref.read(featureAccessProvider).hasAllLineStyles
              ? ShotLineChange(shape: saved, presetId: preset?.id)
              : ShotLineChange(color: saved.color),
        );
    Navigator.of(context).popUntil((Route<void> route) => route.isFirst);
  }
}
