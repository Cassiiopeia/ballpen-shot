import 'dart:io';

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/dev_tools/application/dev_crash_action.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_e2e_actions.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_e2e_inputs.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_screen_name_report.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_playback_position_section.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_toggle_row.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_section.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/presentation/pages/editor_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_confirm_dialog.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_segmented_control.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// E2E 탭: 입력 영상 열기, 보관함 비우기, 예시 샷 채우기, 분석 결과 강제, 재생 위치 지정, 애니메이션 끄기, 화면 이름 복사
/// 영상은 simctl·adb push 로 앱 문서 폴더/e2e_inputs 에 넣음 (파일 선택 창 없음)
class DevE2eTab extends ConsumerStatefulWidget {
  const DevE2eTab({super.key, required this.navigatorKey});

  // 시트를 닫고 편집 화면을 올릴 최상위 Navigator
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  ConsumerState<DevE2eTab> createState() => _DevE2eTabState();
}

class _DevE2eTabState extends ConsumerState<DevE2eTab> {
  // 분석 결과 강제 선택지: 타구 수(0 끔), 첫 타구 시각(초)
  static const List<int> _forcedFlightCountChoices = <int>[0, 1, 2, 3];
  static const List<int> _forcedImpactSecondChoices = <int>[2, 5, 8];
  // 시트가 내려가 아래 화면이 Semantics 에 다시 드러날 때까지 기다리는 시간 (시트 닫힘 애니메이션보다 길게)
  static const Duration _sheetCloseWait = Duration(milliseconds: 600);

  String? _message;

  void _showMessage(String message) {
    if (mounted) setState(() => _message = message);
  }

  /// 시트 닫기 > 입력 영상을 샷으로 열어 편집 화면으로 (열 수 없으면 안내 한 줄)
  Future<void> _openInputVideo(File videoFile) async {
    final NavigatorState? navigator = widget.navigatorKey.currentState;
    final DevOpenedVideo? openedVideo = await ref
        .read(devE2eActionsProvider)
        .openInputVideo(videoFile);
    if (openedVideo == null || navigator == null) {
      return _showMessage('영상을 열 수 없어요');
    }
    ref.read(editorSessionProvider.notifier).open(openedVideo.session);
    // 시트(Navigator.of(context))를 닫고, 컨트롤러 소유권은 EditorPage 로 이전
    if (mounted) Navigator.of(context).pop();
    await navigator.push(
      BsFadeScaleRoute<void>(
        builder: (BuildContext context) =>
            EditorPage(controller: openedVideo.controller),
      ),
    );
  }

  Future<void> _clearLibrary() async {
    final bool isConfirmed = await showBsConfirmDialog(
      context: context,
      title: '보관함을 비울까요?',
      message: '저장된 샷과 영상 사본이 모두 삭제돼요.',
      confirmLabel: '비우기',
      cancelLabel: AppLocalizations.of(context).commonCancel,
      isDestructive: true,
    );
    if (!isConfirmed) return;
    final int clearedCount = await ref
        .read(devE2eActionsProvider)
        .clearLibrary();
    _showMessage('샷 $clearedCount개를 삭제했어요');
  }

  Future<void> _fillExampleShots() async {
    final bool isFilled = await ref
        .read(devE2eActionsProvider)
        .fillExampleShots();
    _showMessage(
      isFilled
          ? '예시 샷 5개를 채웠어요 (분석 중·완료·못 찾음·실패·적용 대기)'
          : 'e2e_inputs 폴더에 영상이 없어요',
    );
  }

  /// 확인 > 앱 비정상 종료 (다음 실행에서 크래시 보고 시트 확인)
  Future<void> _crashApp() async {
    final bool isConfirmed = await showBsConfirmDialog(
      context: context,
      title: '앱을 비정상 종료할까요?',
      message: '몇 초 뒤 앱이 크래시로 꺼져요. 다시 켜면 보고서 시트가 떠요.',
      confirmLabel: '종료하기',
      cancelLabel: AppLocalizations.of(context).commonCancel,
      isDestructive: true,
    );
    if (!isConfirmed) return;
    _showMessage('몇 초 뒤 앱이 꺼져요');
    await DevCrashAction.crashApp();
  }

  /// 시트 닫기 > 아래 화면의 조작 요소 이름 목록 복사 (결과 요약은 로그, 시트가 닫혀 안내 줄 없음)
  Future<void> _copyScreenNames() async {
    Navigator.of(context).pop();
    await Future<void>.delayed(_sheetCloseWait);
    final String report = await DevScreenNameReport.buildFromCurrentScreen();
    await Clipboard.setData(ClipboardData(text: report));
    AppLogger.info(
      'dev e2e',
      'screen names copied : ${report.split('\n').first}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<File>> inputFiles = ref.watch(
      devE2eInputFilesProvider,
    );
    final DevSimulation simulation = ref.watch(devSimulationProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DevToolsSection(
          title: '입력 영상 (${DevE2eInputs.directoryName})',
          children: <Widget>[
            ..._buildInputRows(inputFiles.value ?? const <File>[]),
            BsPillButton(
              label: '목록 새로고침',
              icon: Icons.refresh_rounded,
              isExpanded: true,
              onPressed: () => ref.invalidate(devE2eInputFilesProvider),
            ),
          ],
        ),
        DevToolsMessageLine(message: _message),
        DevToolsSection(
          title: '보관함',
          children: <Widget>[
            BsPillButton(
              label: '예시 샷 채우기',
              icon: Icons.playlist_add_rounded,
              isExpanded: true,
              onPressed: _fillExampleShots,
            ),
            BsPillButton(
              label: '보관함 비우기',
              icon: Icons.delete_outline_rounded,
              isDestructive: true,
              isExpanded: true,
              onPressed: _clearLibrary,
            ),
          ],
        ),
        ..._buildForcedResultSection(simulation),
        DevPlaybackPositionSection(onMessage: _showMessage),
        DevToolsSection(
          title: '화면',
          children: <Widget>[
            DevToggleRow(
              label: '애니메이션 끄기',
              isOn: simulation.isAnimationDisabled,
              onChanged: (bool isOn) => ref
                  .read(devSimulationProvider.notifier)
                  .update(
                    (DevSimulation current) =>
                        current.copyWith(isAnimationDisabled: isOn),
                  ),
            ),
            BsPillButton(
              label: '화면 이름 복사',
              icon: Icons.label_outline_rounded,
              isExpanded: true,
              onPressed: _copyScreenNames,
            ),
          ],
        ),
        DevToolsSection(
          title: '종료',
          children: <Widget>[
            BsPillButton(
              label: '앱 비정상 종료',
              icon: Icons.error_outline_rounded,
              isDestructive: true,
              isExpanded: true,
              onPressed: _crashApp,
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _buildInputRows(List<File> files) {
    if (files.isEmpty) {
      return <Widget>[
        Text(
          '영상이 없어요',
          style: BsTypography.label.copyWith(color: BsColors.textSecondary),
        ),
      ];
    }
    return <Widget>[
      for (final File file in files)
        BsPillButton(
          label: file.uri.pathSegments.last,
          icon: Icons.play_circle_outline_rounded,
          isExpanded: true,
          onPressed: () => _openInputVideo(file),
        ),
    ];
  }

  /// 분석 결과 강제: 타구 수(끔·1·2·3) + 첫 타구 시각
  List<Widget> _buildForcedResultSection(DevSimulation simulation) {
    final DevE2eActions actions = ref.read(devE2eActionsProvider);
    return <Widget>[
      DevToolsSection(
        title: '분석 결과 강제',
        children: <Widget>[
          BsSegmentedControl<int>(
            options: <BsSegmentOption<int>>[
              for (final int count in _forcedFlightCountChoices)
                BsSegmentOption<int>(
                  label: count == 0 ? '끔' : '타구 $count개',
                  value: count,
                ),
            ],
            selectedValue: simulation.forcedFlightCount,
            onChanged: (int count) =>
                actions.setForcedResult(flightCount: count),
          ),
          BsSegmentedControl<int>(
            options: <BsSegmentOption<int>>[
              for (final int seconds in _forcedImpactSecondChoices)
                BsSegmentOption<int>(label: '$seconds초', value: seconds),
            ],
            selectedValue: simulation.forcedImpactSeconds,
            onChanged: (int seconds) => actions.setForcedResult(
              flightCount: simulation.forcedFlightCount,
              impactSeconds: seconds,
            ),
          ),
        ],
      ),
    ];
  }
}
