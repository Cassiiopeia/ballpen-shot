import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/settings/presentation/widgets/settings_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 설정 "권한" 묶음: 사진 저장 상태, 꺼져 있으면 [설정 열기] (알림 줄은 #152)
/// 설정 앱에서 돌아오면(앱 다시 활성) 상태를 다시 읽음
class PermissionSettingsSection extends ConsumerStatefulWidget {
  const PermissionSettingsSection({super.key});

  static const String sectionTitle = '권한';
  static const String photoSaveTitle = BsLabels.saveToGallery;
  // 상태 값 3개: 허용, 거절·제한, 아직 묻지 않음
  static const String grantedLabel = '켜짐';
  static const String deniedLabel = '꺼짐';
  static const String notRequestedLabel = '저장할 때 물어봐요';

  static String statusLabelOf(AppPermissionStatus status) => switch (status) {
    AppPermissionStatus.granted => grantedLabel,
    AppPermissionStatus.denied => deniedLabel,
    AppPermissionStatus.notRequested => notRequestedLabel,
  };

  @override
  ConsumerState<PermissionSettingsSection> createState() =>
      _PermissionSettingsSectionState();
}

class _PermissionSettingsSectionState
    extends ConsumerState<PermissionSettingsSection> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () => ref.invalidate(photoSaveAccessStatusProvider),
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 읽는 중·실패면 값 칸을 비워 둠 (잘못된 상태를 보여 주지 않음)
    final AppPermissionStatus? photoSaveStatus = ref
        .watch(photoSaveAccessStatusProvider)
        .value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // 묶음 제목: 줄 안 아이콘과 같은 시작선
        Semantics(
          header: true,
          child: const Padding(
            padding: EdgeInsets.fromLTRB(
              BsSpacing.lg,
              BsSpacing.xl,
              BsSpacing.lg,
              BsSpacing.sm,
            ),
            child: Text(
              PermissionSettingsSection.sectionTitle,
              style: BsTypography.sectionTitle,
            ),
          ),
        ),
        // 설정 앱에서 돌아와 상태가 바뀌면 줄 오른쪽이 부드럽게 바뀜
        BsPanel(
          radius: BsRadius.lg,
          child: AnimatedSize(
            duration: BsMotion.resolve(context, BsMotion.normal),
            curve: BsMotion.curve,
            child: SettingsRow(
              icon: Icons.photo_library_outlined,
              title: PermissionSettingsSection.photoSaveTitle,
              valueText: photoSaveStatus == null
                  ? null
                  : PermissionSettingsSection.statusLabelOf(photoSaveStatus),
              trailingAction: photoSaveStatus == AppPermissionStatus.denied
                  ? BsPillButton(
                      label: BsLabels.openSettings,
                      isCompact: true,
                      onPressed: _onOpenSettingsPressed,
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  void _onOpenSettingsPressed() {
    BsHaptics.light();
    unawaited(ref.read(appSettingsOpenerProvider).open());
  }
}
