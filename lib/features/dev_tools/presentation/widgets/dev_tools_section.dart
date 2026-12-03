import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 개발자 도구 묶음: 제목 + 안쪽 줄들 (줄 사이·묶음 아래 여백 통일)
class DevToolsSection extends StatelessWidget {
  const DevToolsSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: BsSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: BsTypography.sectionTitle),
          for (final Widget child in children)
            Padding(
              padding: const EdgeInsets.only(top: BsSpacing.sm),
              child: child,
            ),
        ],
      ),
    );
  }
}

/// 결과 한 줄: 동작 뒤 안내 문구 (없으면 자리 차지 안 함)
class DevToolsMessageLine extends StatelessWidget {
  const DevToolsMessageLine({super.key, required this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final String? message = this.message;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: BsSpacing.md),
      child: Text(
        message,
        style: BsTypography.label.copyWith(color: BsColors.textSecondary),
      ),
    );
  }
}
