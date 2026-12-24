import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 타구 줄 안내 문구: 배치는 [EditorContextLine] 이 결정
class EditorContextHint extends StatelessWidget {
  const EditorContextHint(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final bool isStacked = EditorContextLine.isStacked(context);
    return BsRiseIn(
      child: Text(
        message,
        // 줄을 나눈 큰 글자에서는 전체 문구 표시
        maxLines: isStacked ? null : 2,
        overflow: isStacked ? null : TextOverflow.ellipsis,
        style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
      ),
    );
  }
}

/// 타구 줄 안내·버튼 배치: 좌우 여백(영상 위 줄 바깥 여백 sm과 합쳐 화면 가장자리 여백), 자식 순서대로 등장 지연
/// 큰 글자에서 안내가 있으면 안내 위 > 버튼 아래 두 줄, Spacer·Expanded·Flexible은 지연 없이 그대로 배치
class EditorContextLine extends StatelessWidget {
  const EditorContextLine({super.key, required this.children});

  final List<Widget> children;

  // 이 배율을 넘으면 안내와 버튼을 한 줄에 두지 않음
  static const double _stackedTextScale = 1.3;

  static bool isStacked(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) > _stackedTextScale;

  @override
  Widget build(BuildContext context) {
    final bool hasHint = children.any(
      (Widget child) => child is EditorContextHint,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: BsSpacing.sm),
      child: hasHint && isStacked(context) ? _buildStacked() : _buildRow(),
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

  Widget _buildStacked() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final Widget hint in children.whereType<EditorContextHint>())
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BsSpacing.sm,
              BsSpacing.sm,
              BsSpacing.sm,
              BsSpacing.xxs,
            ),
            child: hint,
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            for (final (int childIndex, Widget child) in children.indexed)
              if (child is! EditorContextHint && child is! Spacer)
                _buildAnimated(childIndex, child),
          ],
        ),
      ],
    );
  }

  Widget _buildAnimated(int childIndex, Widget child) {
    return Padding(
      padding: EdgeInsets.only(
        right: childIndex == children.length - 1 ? 0 : BsSpacing.xs,
      ),
      child: BsRiseIn(delay: BsMotion.staggerStep * childIndex, child: child),
    );
  }
}
