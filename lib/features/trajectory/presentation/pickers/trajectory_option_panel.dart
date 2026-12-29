import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_free_note.dart';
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
    this.freeName,
    this.count,
    this.trailing,
    this.isEmbedded = false,
  });

  final String title;
  final Widget child;
  final bool isLocked;
  // 잠긴 선 모양 구역에서 무료인 선 이름 (있으면 꼬리표 대신 한마디)
  final String? freeName;
  // 제목 옆 전체 개수
  final int? count;
  // 제목 줄 오른쪽 끝
  final Widget? trailing;
  final bool isEmbedded;

  /// 구역 제목 (잠긴 구역은 옆에 꼬리표나 무료 선 이름, 좁으면 다음 줄)
  static Widget buildTitle(
    String title, {
    required bool isLocked,
    String? freeName,
    int? count,
  }) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: BsSpacing.sm,
    children: <Widget>[
      Text(title, style: BsTypography.sectionTitle),
      if (count != null)
        Text(
          '$count',
          style: BsTypography.caption.copyWith(color: BsColors.textMeta),
        ),
      if (freeName != null)
        BsFreeNote(freeName)
      else if (isLocked)
        const BsLockMark(),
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

  /// 제목 + 개수 + 잠금 표시 ... 오른쪽 표시
  Widget _buildHeader() {
    final Widget? trailing = this.trailing;
    return Row(
      children: <Widget>[
        Expanded(
          child: buildTitle(
            title,
            isLocked: isLocked,
            freeName: freeName,
            count: count,
          ),
        ),
        ?trailing,
      ],
    );
  }
}
