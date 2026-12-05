import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/playback_time_formatter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_text_input_field.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 피드백 시점 한 줄: 재생 위치 + 짧은 메모 입력 + 빼기
class FieldFeedbackMomentRow extends StatefulWidget {
  const FieldFeedbackMomentRow({
    super.key,
    required this.position,
    required this.initialMemo,
    required this.onMemoChanged,
    required this.onRemovePressed,
    this.isEnabled = true,
  });

  final Duration position;
  final String initialMemo;
  final ValueChanged<String> onMemoChanged;
  final VoidCallback onRemovePressed;
  final bool isEnabled;

  static const String memoHint = '메모';
  static const String removeLabel = '시점 빼기';

  @override
  State<FieldFeedbackMomentRow> createState() => _FieldFeedbackMomentRowState();
}

class _FieldFeedbackMomentRowState extends State<FieldFeedbackMomentRow> {
  late final TextEditingController _memoController = TextEditingController(
    text: widget.initialMemo,
  );

  @override
  void dispose() {
    _memoController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          PlaybackTimeFormatter.format(widget.position),
          // 줄 이름 크기 + 고정폭 숫자 (큰 재생 시간 글꼴은 메모칸보다 튀어 보임)
          style: BsTypography.body.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: BsTypography.timecode.fontFeatures,
          ),
        ),
        const SizedBox(width: BsSpacing.md),
        Expanded(
          child: BsTextInputField(
            controller: _memoController,
            hint: FieldFeedbackMomentRow.memoHint,
            isDense: true,
            isEnabled: widget.isEnabled,
            style: BsSurfaceStyle.outlined,
            onChanged: widget.onMemoChanged,
          ),
        ),
        const SizedBox(width: BsSpacing.xs),
        BsIconButton(
          icon: Icons.close_rounded,
          semanticLabel: FieldFeedbackMomentRow.removeLabel,
          hasBackground: false,
          onPressed: widget.isEnabled ? widget.onRemovePressed : null,
        ),
      ],
    );
  }
}
