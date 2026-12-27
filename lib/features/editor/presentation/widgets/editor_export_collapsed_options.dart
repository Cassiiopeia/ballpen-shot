import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_options_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_summary_row.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';

/// 화질·배속 같은 옵션: 처음에는 지금 값 한 줄 요약, 누르면 칩 줄 (길면 스크롤)
class EditorExportCollapsedOptions extends StatefulWidget {
  const EditorExportCollapsedOptions({super.key, required this.mirrorChoice});

  final ValueNotifier<bool>? mirrorChoice;

  @override
  State<EditorExportCollapsedOptions> createState() =>
      _EditorExportCollapsedOptionsState();
}

class _EditorExportCollapsedOptionsState
    extends State<EditorExportCollapsedOptions> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return BsAnimatedSize(
      alignment: Alignment.topCenter,
      child: _isExpanded
          ? SingleChildScrollView(
              // 칩 줄은 제목과 같은 왼쪽 시작선
              child: SizedBox(
                width: double.infinity,
                child: EditorExportOptionsPanel(
                  mirrorChoice: widget.mirrorChoice,
                ),
              ),
            )
          : EditorExportSummaryRow(
              mirrorChoice: widget.mirrorChoice,
              onPressed: () => setState(() => _isExpanded = true),
            ),
    );
  }
}
