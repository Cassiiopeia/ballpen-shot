import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 선 고르기 구역: 제목(잠긴 구역은 자물쇠) + 내용 판
class TrajectoryOptionPanel extends StatelessWidget {
  const TrajectoryOptionPanel({
    super.key,
    required this.title,
    required this.child,
    this.isLocked = false,
    this.count,
    this.trailing,
    this.isEmbedded = false,
  });

  final String title;
  final Widget child;
  final bool isLocked;
  // 제목 옆 전체 개수
  final int? count;
  // 제목 줄 오른쪽 끝
  final Widget? trailing;
  final bool isEmbedded;

  /// 구역 제목 (잠긴 구역은 옆에 자물쇠)
  static Widget buildTitle(String title, {required bool isLocked}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(title, style: BsTypography.sectionTitle),
      if (isLocked) ...<Widget>[
        const SizedBox(width: BsSpacing.xs),
        const BsLockMark(),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final Widget body = SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _buildHeader(),
          const SizedBox(height: BsSpacing.sm),
          child,
        ],
      ),
    );
    const EdgeInsets inset = EdgeInsets.symmetric(
      horizontal: BsSpacing.cardInset,
      vertical: BsSpacing.md,
    );
    return isEmbedded
        ? Padding(padding: inset, child: body)
        : BsPanel(padding: inset, child: body);
  }

  /// 제목 + 개수 ... 오른쪽 표시
  Widget _buildHeader() {
    final int? count = this.count;
    final Widget? trailing = this.trailing;
    return Row(
      children: <Widget>[
        buildTitle(title, isLocked: isLocked),
        if (count != null) ...<Widget>[
          const SizedBox(width: BsSpacing.sm),
          Text(
            '$count',
            style: BsTypography.caption.copyWith(color: BsColors.textMeta),
          ),
        ],
        if (trailing != null) ...<Widget>[const Spacer(), trailing],
      ],
    );
  }
}
