import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_label_fit.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 타구 줄 안내 문구: 배치는 [EditorContextLine] 이 결정
class EditorContextHint extends StatelessWidget {
  const EditorContextHint(this.message, {super.key});

  final String message;

  static TextStyle get style =>
      BsTypography.caption.copyWith(color: BsColors.textSecondary);

  @override
  Widget build(BuildContext context) {
    // 줄 수 제한 없음: 옆자리 두 줄에 못 들어가면 [EditorContextLine] 이 윗줄로 올림
    return BsRiseIn(
      child: Text(
        KoreanLineBreak.keepWordsWhole(message),
        semanticsLabel: message,
        style: style,
      ),
    );
  }
}

/// 타구 줄 안내·버튼 배치: 좌우 여백(영상 위 줄 바깥 여백 sm과 합쳐 화면 가장자리 여백), 자식 순서대로 등장 지연
/// 안내가 버튼 옆 두 줄에 못 들어가면 안내 위 > 버튼 아래, Spacer·Expanded·Flexible은 지연 없이 그대로 배치
/// 버튼이 한 줄에 다 안 들어가거나 큰 글자(안내 없는 줄)면 줄을 바꿔 모두 보임
class EditorContextLine extends StatelessWidget {
  const EditorContextLine({super.key, required this.children});

  final List<Widget> children;

  // 버튼 옆 안내의 최대 줄 수
  static const int _maximumHintLines = 2;

  /// 안내 옆에 others 를 두고도 안내가 두 줄 안에 들어가는지
  static bool canFitBeside(
    BuildContext context, {
    required String message,
    required double maximumWidth,
    required Iterable<Widget> others,
  }) {
    // 안내 옆 간격 sm + 옆자리 사이 간격 xs
    final double occupiedWidth =
        BsSpacing.sm - BsSpacing.xs + _toOccupiedWidth(context, others);
    return BsLabelFit.canFitLines(
      context,
      KoreanLineBreak.keepWordsWhole(message),
      EditorContextHint.style,
      maximumWidth: maximumWidth - occupiedWidth,
      maximumLines: _maximumHintLines,
    );
  }

  /// 자식들이 한 줄에서 차지하는 폭 (자식마다 사이 간격 xs 포함)
  static double _toOccupiedWidth(
    BuildContext context,
    Iterable<Widget> widgets,
  ) {
    double occupiedWidth = 0;
    for (final Widget widget in widgets) {
      if (widget is Spacer) continue;
      occupiedWidth +=
          switch (widget) {
            BsPillButton() => widget.measureWidth(context),
            BsIconButton() => BsSizes.iconButton,
            // 남는 폭을 쓰는 자리(점 번호)는 최소 폭, 그 밖은 작은 표시 아이콘
            Expanded() => BsSizes.touchTarget,
            _ => BsSizes.iconSmall,
          } +
          BsSpacing.xs;
    }
    return occupiedWidth;
  }

  @override
  Widget build(BuildContext context) {
    final EditorContextHint? hint = children
        .whereType<EditorContextHint>()
        .firstOrNull;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          if (hint == null) {
            return _canFitButtons(context, constraints.maxWidth)
                ? _buildRow()
                : _buildWrapped();
          }
          return canFitBeside(
                context,
                message: hint.message,
                maximumWidth: constraints.maxWidth,
                others: children.where((Widget child) => child != hint),
              )
              ? _buildRow()
              : _buildStacked(hint);
        },
      ),
    );
  }

  /// 안내 없는 줄: 큰 글자가 아니고 마지막 자식 뒤 간격을 뺀 폭이 들어가는지
  bool _canFitButtons(BuildContext context, double maximumWidth) =>
      !BsTypography.isLargeText(context) &&
      _toOccupiedWidth(context, children) - BsSpacing.xs <= maximumWidth;

  /// 오른쪽 정렬로 여러 줄 (남는 폭 자리는 내용 크기로)
  Widget _buildWrapped() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: BsSpacing.sm),
      child: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: BsSpacing.xs,
        runSpacing: BsSpacing.xs,
        children: <Widget>[
          for (final Widget child in children)
            if (child is! Spacer) child is Expanded ? child.child : child,
        ],
      ),
    );
  }

  Widget _buildRow() {
    return Row(
      children: <Widget>[
        for (final (int childIndex, Widget child) in children.indexed)
          if (child is EditorContextHint)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: BsSpacing.sm),
                child: child,
              ),
            )
          else if (child is Spacer || child is Expanded || child is Flexible)
            child
          else
            _buildAnimated(childIndex, child),
      ],
    );
  }

  /// 윗줄: 표시 아이콘 + 안내, 아랫줄: 버튼
  Widget _buildStacked(EditorContextHint hint) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            BsSpacing.sm,
            BsSpacing.sm,
            BsSpacing.sm,
            BsSpacing.xxs,
          ),
          child: Row(
            children: <Widget>[
              for (final Widget child in children)
                if (_isMark(child)) ...<Widget>[
                  child,
                  const SizedBox(width: BsSpacing.sm),
                ],
              Expanded(child: hint),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          runSpacing: BsSpacing.xs,
          children: <Widget>[
            for (final (int childIndex, Widget child) in children.indexed)
              if (child is BsPillButton) _buildAnimated(childIndex, child),
          ],
        ),
      ],
    );
  }

  static bool _isMark(Widget child) =>
      child is! EditorContextHint && child is! BsPillButton && child is! Spacer;

  Widget _buildAnimated(int childIndex, Widget child) {
    return Padding(
      padding: EdgeInsets.only(
        right: childIndex == children.length - 1 ? 0 : BsSpacing.xs,
      ),
      child: BsRiseIn(delay: BsMotion.staggerStep * childIndex, child: child),
    );
  }
}
