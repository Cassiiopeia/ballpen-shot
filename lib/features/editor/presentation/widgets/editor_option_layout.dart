import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_free_note.dart';
import 'package:ballpen_shot/presentation/design/components/bs_lock_mark.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 옵션 패널 공통 틀: 좌우 가장자리 여백, 내용이 패널 높이를 넘으면 세로 스크롤
class EditorOptionPanelScroll extends StatelessWidget {
  const EditorOptionPanelScroll({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: BsSpacing.screenEdge,
        vertical: BsSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (int childIndex, Widget child) in children.indexed) ...[
            if (childIndex > 0) const SizedBox(height: BsSpacing.sm),
            child,
          ],
        ],
      ),
    );
  }
}

/// 옵션 한 칸: 작은 회색 이름 > 고르는 조작
class EditorOptionField extends StatelessWidget {
  const EditorOptionField({
    super.key,
    required this.label,
    required this.child,
    this.isLabelInline = false,
    this.freeName,
  });

  final String label;
  final Widget child;
  // 이름 옆 자물쇠
  // 잠긴 칸에서 무료인 값의 이름 (null: 잠기지 않음)
  final String? freeName;
  // true: 이름을 조작 왼쪽 같은 줄에 둠 (패널 높이를 줄일 때, #414)
  final bool isLabelInline;

  @override
  Widget build(BuildContext context) {
    if (isLabelInline) {
      return Row(
        children: <Widget>[
          _buildLabel(),
          const SizedBox(width: BsSpacing.sm),
          Expanded(child: child),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _buildLabel(isShrinkable: true),
        const SizedBox(height: BsSpacing.xs),
        child,
      ],
    );
  }

  /// isShrinkable: 폭이 정해진 자리에서 긴 이름을 줄여 넣음 (같은 줄 배치는 폭이 없어 그대로)
  Widget _buildLabel({bool isShrinkable = false}) {
    final Widget text = Text(
      label,
      maxLines: 1,
      style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
    );
    final String? freeName = this.freeName;
    final Widget labelRow = freeName == null
        ? text
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              text,
              const SizedBox(width: BsSpacing.xs),
              // 이름과 선택지가 한 줄인 칸은 자리가 좁아 작은 꼬리표만
              isShrinkable ? BsFreeNote(freeName) : const BsLockMark(),
            ],
          );
    return isShrinkable
        ? FittedBox(fit: BoxFit.scaleDown, child: labelRow)
        : labelRow;
  }
}

/// 두 칸 한 줄: 같은 폭으로 나눔 (오른쪽이 없으면 왼쪽만 절반 폭), third가 있으면 세 칸
class EditorOptionPair extends StatelessWidget {
  const EditorOptionPair({
    super.key,
    required this.first,
    this.second,
    this.third,
    this.firstChoiceLabels = const <String>[],
    this.stackedSecond,
  });

  final Widget first;
  final Widget? second;
  final Widget? third;
  // 첫 칸의 선택지: 절반 폭에서 글자가 작아지면 두 칸을 위아래로 한 줄씩
  final List<String> firstChoiceLabels;
  // 위아래로 놓을 때의 둘째 칸 (이름을 같은 줄에 두어 패널 높이를 줄임)
  final Widget? stackedSecond;

  @override
  Widget build(BuildContext context) {
    // 큰 글자: 절반 폭에서는 선택지 글자가 작아지거나 끊겨 위아래로
    if (BsTypography.isLargeText(context)) return _buildStacked();
    if (firstChoiceLabels.isEmpty) return _buildSideBySide();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) =>
          BsSegmentedControl.isCramped(
            context,
            firstChoiceLabels,
            (constraints.maxWidth - BsSpacing.md) / 2,
          )
          ? _buildStacked()
          : _buildSideBySide(),
    );
  }

  Widget _buildStacked() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      first,
      for (final Widget below in <Widget?>[
        stackedSecond ?? second,
        third,
      ].nonNulls) ...<Widget>[const SizedBox(height: BsSpacing.sm), below],
    ],
  );

  Widget _buildSideBySide() {
    final Widget? second = this.second;
    return Row(
      // 위 정렬: 칸마다 라벨 높이가 달라도 이름 줄이 나란함 (#414)
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: first),
        const SizedBox(width: BsSpacing.md),
        Expanded(child: second ?? const SizedBox.shrink()),
        if (third case final Widget third) ...<Widget>[
          const SizedBox(width: BsSpacing.md),
          Expanded(child: third),
        ],
      ],
    );
  }
}
