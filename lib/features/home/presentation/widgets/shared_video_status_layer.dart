import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_linear_progress.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 공유 받기 표시 내용: 복사 중이면 진행 칸, 아니면 안내 한 줄 (둘 다 없으면 비움)
typedef SharedVideoStatus = ({
  bool isCopying,
  int? copyPercent,
  String? message,
});

/// 화면 위쪽에 뜨는 공유 받기 상태 (#332, 편집·설정 화면 위에서도 보이게 루트 Overlay 에 둠)
class SharedVideoStatusLayer extends StatelessWidget {
  const SharedVideoStatusLayer({super.key, required this.status});

  final SharedVideoStatus status;

  @override
  Widget build(BuildContext context) {
    final String? message = status.message;
    if (!status.isCopying && message == null) return const SizedBox.shrink();
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.all(BsSpacing.lg),
          child: Material(
            type: MaterialType.transparency,
            child: status.isCopying
                ? _buildCopyingPanel(AppLocalizations.of(context))
                : BsNoticeToast(message: message!),
          ),
        ),
      ),
    );
  }

  /// 진행률을 모르면 문구만
  Widget _buildCopyingPanel(AppLocalizations texts) {
    final int? copyPercent = status.copyPercent;
    return BsPanel(
      style: BsSurfaceStyle.floatingBar,
      radius: BsRadius.pill,
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.xl,
        vertical: BsSpacing.md,
      ),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              copyPercent == null
                  ? texts.commonImportingVideo
                  : '${texts.commonImportingVideo} $copyPercent%',
              textAlign: TextAlign.center,
              style: BsTypography.label,
            ),
            if (copyPercent != null) ...<Widget>[
              const SizedBox(height: BsSpacing.xs),
              BsLinearProgress(progress: copyPercent / 100),
            ],
          ],
        ),
      ),
    );
  }
}
