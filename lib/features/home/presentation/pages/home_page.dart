import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/analysis_queue/presentation/widgets/analysis_queue_panel.dart';
import 'package:ballpen_shot/features/editor/application/editor_session.dart';
import 'package:ballpen_shot/features/editor/presentation/pages/editor_page.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_pick_video_action.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_start_view.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/library/application/shot_library_state.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/presentation/widgets/shot_library_view.dart';
import 'package:ballpen_shot/features/settings/presentation/pages/settings_page.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 홈 화면: 저장한 샷이 있으면 보관함, 없으면(또는 웹) 시작 화면
/// 영상 고르기·샷 열기 > 편집 대상 지정 > 편집 화면 이동, 여러 영상을 고르면 분석 대기열에 넣고 위쪽에 현황 표시
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key, this.videoPicker = const SwingVideoPicker()});

  final SwingVideoPicker videoPicker;

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

/// 홈 본문 종류: loading 보관함 읽는 중, start 시작 화면, library 보관함
enum _HomeBody { loading, start, library }

class _HomePageState extends ConsumerState<HomePage> {
  static const String _settingsLabel = '설정';

  bool _isOpeningVideo = false;
  bool _hasOpenFailed = false;

  /// 영상 고르기: 선택·초기화 > 기본 스타일로 새 편집
  Future<void> _onPickVideoPressed() {
    return _openEditor(
      openVideo: widget.videoPicker.pickAndOpen,
      createSession: (SwingVideoPickResult pickResult) =>
          EditorSession.newVideo(
            sourceVideoPath: pickResult.sourceVideoPath,
            defaultStyle: _readLibrary()?.defaultStyle,
          ),
    );
  }

  /// 샷 열기: 저장된 영상 사본 초기화 > 이어서 편집
  Future<void> _onShotPressed(Shot shot) {
    final String? videoFilePath = _readLibrary()?.resolveFilePath(
      shot.videoRelativePath,
    );
    return _openEditor(
      openVideo: () async => videoFilePath == null
          ? const SwingVideoPickResult.failed()
          : await widget.videoPicker.openVideoFile(videoFilePath),
      createSession: (_) =>
          EditorSession.savedShot(shot, savedVideoPath: videoFilePath),
    );
  }

  /// 대기열에서 끝난 영상 열기: 분석 결과를 편집기로 넘겨 다시 분석하지 않음
  Future<void> _onFinishedJobPressed(AnalysisJob job) {
    return _openEditor(
      openVideo: () => widget.videoPicker.openVideoFile(job.videoPath),
      createSession: (SwingVideoPickResult pickResult) =>
          EditorSession.newVideo(
            sourceVideoPath: job.videoPath,
            defaultStyle: _readLibrary()?.defaultStyle,
            analysisResult: job.autoTrackResult,
          ),
    );
  }

  /// 저장할 수 없는 환경(웹)에서는 보관함을 읽지 않음
  ShotLibraryState? _readLibrary() {
    if (!ref.read(isShotLibrarySupportedProvider)) return null;
    return ref.read(shotLibraryProvider).value;
  }

  /// 영상 열기 > 성공 시 편집 화면, 실패 시 오류 한 줄
  Future<void> _openEditor({
    required Future<SwingVideoPickResult> Function() openVideo,
    required EditorSession Function(SwingVideoPickResult pickResult)
    createSession,
  }) async {
    if (_isOpeningVideo) return;
    setState(() {
      _isOpeningVideo = true;
      _hasOpenFailed = false;
    });
    final SwingVideoPickResult pickResult = await openVideo();
    final controller = pickResult.controller;
    if (!mounted) {
      await controller?.dispose();
      return;
    }
    setState(() {
      _isOpeningVideo = false;
      _hasOpenFailed = pickResult.status == SwingVideoPickStatus.failed;
    });
    if (pickResult.status == SwingVideoPickStatus.multiple) {
      ref.read(analysisQueueProvider.notifier).enqueue(pickResult.videoPaths);
      return;
    }
    if (controller == null) return;
    ref.read(editorSessionProvider.notifier).open(createSession(pickResult));
    // 컨트롤러 소유권 이전 (EditorPage가 dispose)
    await Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        builder: (BuildContext context) => EditorPage(controller: controller),
      ),
    );
  }

  _HomeBody _watchHomeBody() {
    if (!ref.watch(isShotLibrarySupportedProvider)) return _HomeBody.start;
    return ref.watch(
      shotLibraryProvider.select((AsyncValue<ShotLibraryState> library) {
        final ShotLibraryState? libraryState = library.value;
        // 읽기 실패는 시작 화면으로 (영상 편집은 계속 가능)
        if (libraryState == null) {
          return library.isLoading ? _HomeBody.loading : _HomeBody.start;
        }
        return libraryState.shots.isEmpty ? _HomeBody.start : _HomeBody.library;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final _HomeBody homeBody = _watchHomeBody();
    return Scaffold(
      body: AnimatedSwitcher(
        duration: BsMotion.normal,
        switchInCurve: BsMotion.curve,
        switchOutCurve: BsMotion.curve,
        child: KeyedSubtree(
          key: ValueKey<_HomeBody>(homeBody),
          child: switch (homeBody) {
            _HomeBody.loading => const SizedBox.expand(),
            _HomeBody.start => HomeStartView(
              queuePanel: _buildQueuePanel(),
              pickVideoAction: _buildPickVideoAction(isFloating: false),
              topTrailing: _buildSettingsButton(),
            ),
            _HomeBody.library => ShotLibraryView(
              onShotPressed: _onShotPressed,
              queuePanel: _buildQueuePanel(),
              headerTrailing: Padding(
                padding: const EdgeInsets.only(right: BsSpacing.sm),
                child: _buildSettingsButton(),
              ),
              bottomAction: _buildPickVideoAction(isFloating: true),
            ),
          },
        ),
      ),
    );
  }

  /// 설정 진입 버튼 (시작 화면 오른쪽 위, 보관함 머리 줄)
  Widget _buildSettingsButton() {
    return BsIconButton(
      icon: Icons.settings_rounded,
      semanticLabel: _settingsLabel,
      onPressed: () => Navigator.of(context).push(
        BsFadeScaleRoute<void>(
          builder: (BuildContext context) => const SettingsPage(),
        ),
      ),
    );
  }

  Widget _buildQueuePanel() {
    return AnalysisQueuePanel(onFinishedJobPressed: _onFinishedJobPressed);
  }

  Widget _buildPickVideoAction({required bool isFloating}) {
    return HomePickVideoAction(
      isOpeningVideo: _isOpeningVideo,
      hasOpenFailed: _hasOpenFailed,
      onPressed: _onPickVideoPressed,
      isFloating: isFloating,
    );
  }
}
