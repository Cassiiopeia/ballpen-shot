import 'package:flutter/material.dart' show Icons, TextField, InputDecoration;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_log_filter.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_state_report.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_text_file_sharer_provider.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_text_block.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 진단 탭: 빌드 줄, 상태 전체 복사, 로그 보기(범위·검색·복사), 로그 파일 공유
class DevDiagnosticsTab extends ConsumerStatefulWidget {
  const DevDiagnosticsTab({super.key});

  @override
  ConsumerState<DevDiagnosticsTab> createState() => _DevDiagnosticsTabState();
}

class _DevDiagnosticsTabState extends ConsumerState<DevDiagnosticsTab> {
  // 화면에 그리는 로그 줄 수 상한 (복사·공유는 전체)
  static const int _visibleLogLineLimit = 80;
  static const String _logFileName = 'ballpen_shot_logs.txt';

  final TextEditingController _searchController = TextEditingController();
  DevLogScope _scope = DevLogScope.all;
  String? _message;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> _readFilteredLogLines() => DevLogFilter.apply(
    oldestFirstLines: AppLogger.recentLines(),
    scope: _scope,
    searchText: _searchController.text,
  );

  Future<void> _copyText(String text, String doneMessage) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) setState(() => _message = doneMessage);
  }

  Future<void> _shareLogFile() async {
    try {
      await ref
          .read(devTextFileSharerProvider)
          .share(fileName: _logFileName, text: buildDevLogFileText());
    } catch (error) {
      AppLogger.warning('dev tools', 'log share failed', error: error);
      if (mounted) setState(() => _message = '로그 파일을 공유하지 못했어요');
    }
  }

  @override
  Widget build(BuildContext context) {
    final DevBuildLine buildLine = ref.watch(devBuildLineProvider);
    final List<String> logLines = _readFilteredLogLines();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DevToolsSection(
          title: '빌드',
          children: <Widget>[
            DevTextBlock(
              text:
                  '앱 ${buildLine.appVersion}\n'
                  '빌드 종류 ${buildLine.buildKindName}\n'
                  '기기 ${buildLine.deviceDescription}',
            ),
            BsPillButton(
              label: '상태 전체 복사',
              icon: Icons.copy_rounded,
              isExpanded: true,
              onPressed: () => _copyText(
                ref.read(devStateReportJsonProvider),
                '상태 JSON을 복사했어요',
              ),
            ),
          ],
        ),
        DevToolsMessageLine(message: _message),
        _buildLogSection(logLines),
      ],
    );
  }

  /// 로그 묶음: 범위 선택, 검색, 줄 목록, 복사·파일 공유·새로고침
  Widget _buildLogSection(List<String> logLines) {
    return DevToolsSection(
      title: '로그',
      children: <Widget>[
        BsSegmentedControl<DevLogScope>(
          options: <BsSegmentOption<DevLogScope>>[
            for (final DevLogScope scope in DevLogScope.values)
              BsSegmentOption<DevLogScope>(label: scope.label, value: scope),
          ],
          selectedValue: _scope,
          onChanged: (DevLogScope scope) => setState(() => _scope = scope),
        ),
        _buildSearchField(),
        DevTextBlock(
          text: logLines.take(_visibleLogLineLimit).join('\n'),
          emptyText: '조건에 맞는 로그가 없어요',
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: BsPillButton(
                label: '로그 복사',
                icon: Icons.copy_rounded,
                isExpanded: true,
                onPressed: () => _copyText(
                  logLines.join('\n'),
                  '로그 ${logLines.length}줄을 복사했어요',
                ),
              ),
            ),
            const SizedBox(width: BsSpacing.sm),
            Expanded(
              child: BsPillButton(
                label: '파일 공유하기',
                icon: Icons.ios_share_rounded,
                isExpanded: true,
                onPressed: _shareLogFile,
              ),
            ),
          ],
        ),
        BsPillButton(
          label: '새로고침',
          icon: Icons.refresh_rounded,
          isExpanded: true,
          onPressed: () => setState(() => _message = null),
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return BsPanel(
      radius: BsRadius.inner,
      padding: const EdgeInsets.all(BsSpacing.md),
      child: TextField(
        controller: _searchController,
        onChanged: (_) => setState(() {}),
        cursorColor: BsColors.accent,
        style: BsTypography.body,
        decoration: InputDecoration.collapsed(
          hintText: '로그 검색',
          hintStyle: BsTypography.body.copyWith(color: BsColors.textDisabled),
        ),
      ),
    );
  }
}
