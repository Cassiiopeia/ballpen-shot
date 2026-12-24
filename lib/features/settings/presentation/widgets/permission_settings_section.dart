import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_section_label.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_labels.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';

/// 설정 "권한" 묶음: 사진 저장·알림(#152) 상태, 꺼져 있으면 [설정 열기], 알림을 아직 묻지 않았으면 [켜기]
/// 설정 앱에서 돌아오면(앱 다시 활성) 상태를 다시 읽음
class PermissionSettingsSection extends ConsumerStatefulWidget {
  const PermissionSettingsSection({super.key});

  static const String sectionTitle = '권한';
  static const String photoSaveTitle = BsLabels.saveToGallery;
  static const String notificationTitle = '분석 완료 알림';
  // 상태 값 3개: 허용, 거절·제한, 아직 묻지 않음 (묻는 때는 권한마다 다름)
  static const String grantedLabel = '켜짐';
  static const String deniedLabel = '꺼짐';
  static const String notRequestedLabel = '저장할 때 물어봐요';
  static const String notificationNotRequestedLabel = '분석할 때 물어봐요';
  static const String turnOnLabel = '켜기';

  static String statusLabelOf(
    AppPermissionStatus status, {
    String notRequestedLabel = notRequestedLabel,
  }) => switch (status) {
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
      onResume: () {
        ref.invalidate(photoSaveAccessStatusProvider);
        ref.invalidate(notificationAccessStatusProvider);
      },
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
    final AppPermissionStatus? notificationStatus = ref
        .watch(notificationAccessStatusProvider)
        .value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const BsSectionLabel(PermissionSettingsSection.sectionTitle),
        // 설정 앱에서 돌아와 상태가 바뀌면 줄 오른쪽이 부드럽게 바뀜
        BsAnimatedSize(
          child: BsCardGroup(
            children: <Widget>[
              _buildPermissionRow(
                icon: BsRowIcons.photoSave,
                title: PermissionSettingsSection.photoSaveTitle,
                status: photoSaveStatus,
                notRequestedLabel: PermissionSettingsSection.notRequestedLabel,
              ),
              _buildPermissionRow(
                icon: BsRowIcons.notification,
                title: PermissionSettingsSection.notificationTitle,
                status: notificationStatus,
                notRequestedLabel:
                    PermissionSettingsSection.notificationNotRequestedLabel,
                onTurnOnPressed: _onTurnOnNotificationPressed,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 권한 한 줄: 상태 값, 꺼져 있으면 [설정 열기], 아직 묻지 않았고 바로 물을 수 있으면 [켜기]
  Widget _buildPermissionRow({
    required IconData icon,
    required String title,
    required AppPermissionStatus? status,
    required String notRequestedLabel,
    VoidCallback? onTurnOnPressed,
  }) {
    final String? statusLabel = status == null
        ? null
        : PermissionSettingsSection.statusLabelOf(
            status,
            notRequestedLabel: notRequestedLabel,
          );
    final bool isDenied = status == AppPermissionStatus.denied;
    final VoidCallback? onButtonPressed = isDenied
        ? _onOpenSettingsPressed
        : status == AppPermissionStatus.notRequested
        ? onTurnOnPressed
        : null;
    return BsListRow(
      icon: icon,
      title: title,
      // 버튼이 붙는 줄은 상태를 이름 아래에 (좁은 화면에서 이름이 꺾이지 않게)
      description: onButtonPressed != null ? statusLabel : null,
      valueText: onButtonPressed != null ? null : statusLabel,
      trailing: onButtonPressed != null
          ? BsPillButton(
              label: isDenied
                  ? BsLabels.openSettings
                  : PermissionSettingsSection.turnOnLabel,
              isCompact: true,
              onPressed: onButtonPressed,
            )
          : null,
    );
  }

  /// OS 알림 요청 창 > 상태 다시 읽기
  Future<void> _onTurnOnNotificationPressed() async {
    BsHaptics.light();
    await ref.read(notificationAccessProvider).request();
    if (mounted) ref.invalidate(notificationAccessStatusProvider);
  }

  void _onOpenSettingsPressed() {
    BsHaptics.light();
    unawaited(ref.read(appSettingsOpenerProvider).open());
  }
}
