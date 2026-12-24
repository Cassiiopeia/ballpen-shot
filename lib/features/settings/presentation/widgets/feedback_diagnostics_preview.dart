import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_card_group.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_row_icons.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 보낼 진단 정보: 접힌 줄 "함께 보내는 내용", 누르면 실제로 첨부될 텍스트 전체를 펼침
class FeedbackDiagnosticsPreview extends StatefulWidget {
  const FeedbackDiagnosticsPreview({super.key, required this.previewText});

  final String previewText;

  @override
  State<FeedbackDiagnosticsPreview> createState() =>
      _FeedbackDiagnosticsPreviewState();
}

class _FeedbackDiagnosticsPreviewState
    extends State<FeedbackDiagnosticsPreview> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return BsCardGroup(
      // 접힌 동안 구분선이 남지 않게 줄과 본문을 한 칸으로
      children: <Widget>[
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            BsListRow(
              icon: BsRowIcons.diagnosticsPreview,
              title: AppLocalizations.of(context).feedbackPreviewTitle,
              onPressed: () => setState(() => _isExpanded = !_isExpanded),
              trailing: Icon(
                _isExpanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                color: BsColors.textSecondary,
              ),
            ),
            BsAnimatedSize(
              child: _isExpanded
                  ? Padding(
                      padding: const EdgeInsets.all(BsSpacing.lg),
                      child: Text(
                        widget.previewText,
                        style: BsTypography.caption.copyWith(
                          color: BsColors.textSecondary,
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ],
    );
  }
}
