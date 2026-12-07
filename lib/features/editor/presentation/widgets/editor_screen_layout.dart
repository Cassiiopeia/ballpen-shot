import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_chrome_visibility.dart';
import 'package:ballpen_shot/features/editor/application/editor_flight_loop_preview.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_overlays.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 편집 화면 배치: 영상이 화면 전체(위 정렬, 상태 표시줄 밑까지), 위 줄·타임라인·옵션 시트·도크는 위아래 가장자리에만 겹침 (고정 영역 없음)
/// 겹침 표시 3상태: 보임, 위 줄 자동 숨김(영상 한 번 탭 > 보임), 몰입(영상 두 번 탭, 도크까지 숨김)
/// 영상 확대 상태 소유 (위 줄의 원래 크기 버튼과 공유), 프리셋·효과 시트가 열린 동안 타구 구간 반복
class EditorScreenLayout extends ConsumerStatefulWidget {
  const EditorScreenLayout({
    super.key,
    required this.playback,
    required this.video,
    required this.videoAspectRatio,
    required this.onClosePressed,
    this.onDonePressed,
    this.onExportPressed,
    this.isSavingShot = false,
    this.testBuildAction,
  });

  final EditorPlayback playback;
  final Widget video;
  final double videoAspectRatio;
  final VoidCallback onClosePressed;
  // null: 저장 불가 (웹) > 완료·즐겨찾기·기본값 버튼 숨김
  final VoidCallback? onDonePressed;
  // null: 영상 저장 불가 (웹, 영상 파일 경로 없음) > 영상 저장 버튼 숨김
  final VoidCallback? onExportPressed;
  final bool isSavingShot;
  // 위 줄 테스트 빌드 전용 버튼 (정식 빌드는 null)
  final Widget? testBuildAction;

  @override
  ConsumerState<EditorScreenLayout> createState() => _EditorScreenLayoutState();
}

class _EditorScreenLayoutState extends ConsumerState<EditorScreenLayout>
    with SingleTickerProviderStateMixin {
  // 구간 반복을 켜는 탭 (고른 효과가 움직이며 어떻게 보이는지 확인)
  static const Set<EditorTab> _loopPreviewTabs = <EditorTab>{
    EditorTab.preset,
    EditorTab.effect,
  };

  final ValueNotifier<CanvasZoom> _canvasZoom = ValueNotifier<CanvasZoom>(
    CanvasZoom.identity,
  );
  // 아래 유리 판 위 가장자리 y (화면 기준 = 위 정렬 영상 기준, 재기 전에는 무한대)
  final ValueNotifier<double> _bottomPanelTop = ValueNotifier<double>(
    double.infinity,
  );
  late final AnimationController _zoomResetController;
  CanvasZoom _zoomResetStart = CanvasZoom.identity;
  late final EditorChromeVisibility _chromeVisibility;
  late final EditorFlightLoopPreview _flightLoopPreview;
  // 빈 곳 직전 탭 (두 번 탭 판정: 시계 기준 시각·위치)
  final Stopwatch _tapClock = Stopwatch()..start();
  Duration? _lastEmptyTapTime;
  Offset _lastEmptyTapPosition = Offset.zero;

  @override
  void initState() {
    super.initState();
    _zoomResetController = AnimationController(
      vsync: this,
      duration: BsMotion.normal,
    )..addListener(_onZoomResetTick);
    _chromeVisibility = EditorChromeVisibility(
      hideDelay: BsMotion.chromeAutoHideDelay,
      // 옵션을 고르는 중(시트 열림·정지)에는 숨기지 않음
      canAutoHide: () =>
          widget.playback.isPlaying.value ||
          !ref.read(editorProvider).isOptionSheetOpen,
    );
    _flightLoopPreview = EditorFlightLoopPreview(playback: widget.playback);
  }

  @override
  void dispose() {
    _flightLoopPreview.dispose();
    _chromeVisibility.dispose();
    _zoomResetController.dispose();
    _canvasZoom.dispose();
    _bottomPanelTop.dispose();
    super.dispose();
  }

  /// 원래 크기: 현재 확대 상태 > 1배로 애니메이션
  void _onResetZoomPressed() {
    _zoomResetStart = _canvasZoom.value;
    _zoomResetController.forward(from: 0);
  }

  void _onZoomResetTick() {
    _canvasZoom.value = CanvasZoom.lerp(
      _zoomResetStart,
      CanvasZoom.identity,
      BsMotion.curve.transform(_zoomResetController.value),
    );
  }

  /// 구간 반복 대상: 프리셋·효과 시트가 열려 있을 때 선택한 타구 (선택 없으면 첫 타구)
  BallFlight? _toLoopPreviewFlight(EditorState state) {
    if (!state.isOptionSheetOpen ||
        !_loopPreviewTabs.contains(state.selectedTab)) {
      return null;
    }
    final BallFlight? selectedFlight = state.selectedFlight;
    if (selectedFlight != null) return selectedFlight;
    for (final BallFlight flight in state.flights) {
      if (flight.markerTime != null) return flight;
    }
    return null;
  }

  void _onLoopPreviewFlightChanged(BallFlight? _, BallFlight? flight) {
    if (flight == null) {
      _flightLoopPreview.stop();
      return;
    }
    _flightLoopPreview.start(flight);
  }

  /// 영상 한 번 탭을 화면이 먼저 씀: 몰입 끝, 숨긴 겹침 보이기 (편집으로 넘기지 않음)
  bool _shouldInterceptVideoTap() {
    if (_chromeVisibility.isImmersive) {
      // 몰입을 끈 탭이 다음 두 번 탭의 첫 탭으로 세어지지 않게
      _lastEmptyTapTime = null;
      _chromeVisibility.toggleImmersive();
      return true;
    }
    if (_chromeVisibility.isChromeVisible) return false;
    _chromeVisibility.showChrome();
    return true;
  }

  /// 빈 곳 탭: 두 번 탭 > 몰입 보기, 옵션 시트가 열려 있으면 닫기 (선택 해제 대신)
  /// 선·손잡이를 누른 탭은 여기 오지 않음 (빗나간 뒤 다시 눌러 고르는 경우는 몰입으로 세지 않음)
  bool _tryUseEmptyVideoSpaceTap(Offset position) {
    final Duration tapTime = _tapClock.elapsed;
    final Duration? lastTapTime = _lastEmptyTapTime;
    if (lastTapTime != null &&
        tapTime - lastTapTime < kDoubleTapTimeout &&
        (position - _lastEmptyTapPosition).distance < kDoubleTapSlop) {
      _lastEmptyTapTime = null;
      _chromeVisibility.toggleImmersive();
      return true;
    }
    _lastEmptyTapTime = tapTime;
    _lastEmptyTapPosition = position;
    if (!ref.read(editorProvider).isOptionSheetOpen) return false;
    ref.read(editorProvider.notifier).closeOptionSheet();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<BallFlight?>(
      editorProvider.select(_toLoopPreviewFlight),
      _onLoopPreviewFlightChanged,
    );
    return Listener(
      // 닿아 있는 동안 숨기지 않고, 손 뗀 뒤부터 자동 숨김 시간 계산
      onPointerDown: (_) => _chromeVisibility.onTouchStarted(),
      onPointerUp: (_) => _chromeVisibility.onTouchEnded(),
      onPointerCancel: (_) => _chromeVisibility.onTouchEnded(),
      child: ListenableBuilder(
        listenable: _chromeVisibility,
        builder: (BuildContext context, _) {
          return _buildVideoStage();
        },
      ),
    );
  }

  /// 영상 > 위·아래 가장자리 겹침
  Widget _buildVideoStage() {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: EditorVideoCanvas(
            playback: widget.playback,
            video: widget.video,
            videoAspectRatio: widget.videoAspectRatio,
            canvasZoom: _canvasZoom,
            bottomPanelTop: _bottomPanelTop,
            shouldInterceptTap: _shouldInterceptVideoTap,
            onEmptySpaceTapped: _tryUseEmptyVideoSpaceTap,
          ),
        ),
        EditorVideoOverlays(
          playback: widget.playback,
          chromeVisibility: _chromeVisibility,
          canvasZoom: _canvasZoom,
          onResetZoomPressed: _onResetZoomPressed,
          onClosePressed: widget.onClosePressed,
          onBottomPanelTopChanged: (double top) => _bottomPanelTop.value = top,
          onDonePressed: widget.onDonePressed,
          onExportPressed: widget.onExportPressed,
          isSavingShot: widget.isSavingShot,
          testBuildAction: widget.testBuildAction,
        ),
      ],
    );
  }
}
