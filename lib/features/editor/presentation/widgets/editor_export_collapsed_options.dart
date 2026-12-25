import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_options_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 화질·배속 같은 옵션: 처음에는 접어 두고 바로 저장이 기본, 펼치면 칩 줄 (길면 스크롤)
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
          : BsPillButton(
              label: AppLocalizations.of(context).editorChangeOptions,
              icon: Icons.tune_rounded,
              isCompact: true,
              onPressed: () => setState(() => _isExpanded = true),
            ),
    );
  }
}
