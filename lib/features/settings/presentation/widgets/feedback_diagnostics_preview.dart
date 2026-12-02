import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 보낼 진단 정보 미리보기: 제목 + 실제로 첨부될 텍스트 전체
class FeedbackDiagnosticsPreview extends StatelessWidget {
  const FeedbackDiagnosticsPreview({super.key, required this.previewText});

  final String previewText;

  static const String _title = '함께 보내는 내용';

  @override
  Widget build(BuildContext context) {
    return BsGlassPanel(
      radius: BsRadius.lg,
      padding: const EdgeInsets.all(BsSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(_title, style: BsTypography.label),
          const SizedBox(height: BsSpacing.sm),
          Text(
            previewText,
            style: BsTypography.caption.copyWith(color: BsColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
