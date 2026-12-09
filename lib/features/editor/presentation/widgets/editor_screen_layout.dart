import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_flight_loop_preview.dart';
import 'package:ballpen_shot/features/editor/application/editor_guide_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_sheet_coverage_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_indicator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_guide_card.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_bottom_panel.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_top_bar.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_overlays.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 편집 화면 배치: 위 줄 > 영상 영역 > 분석 표시·처음 안내(있을 때) > 아래 판(타임라인·옵션 시트·도크), 영상 밖 요소는 영상을 덮지 않음
/// 영상 확대 상태 소유 (원래 크기 버튼·두 번 탭과 공유), 프리셋·효과 시트가 열린 동안 타구 구간 반복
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
  // 점 끄는 중: 영상 위 겹침을 숨김
  final ValueNotifier<bool> _isPointDragging = ValueNotifier<bool>(false);
  late final AnimationController _zoomController;
  CanvasZoom _zoomStart = CanvasZoom.identity;
  CanvasZoom _zoomTarget = CanvasZoom.identity;
  late final EditorFlightLoopPreview _flightLoopPreview;
  // 빈 곳 직전 탭 (두 번 탭 판정: 시계 기준 시각·위치)
  final Stopwatch _tapClock = Stopwatch()..start();
  Duration? _lastEmptyTapTime;
  Offset _lastEmptyTapPosition = Offset.zero;
  // 두 번 탭 판정을 기다리는 재생·정지
  Timer? _playbackToggleTimer;

  @override
  void initState() {
    super.initState();
    _zoomController = AnimationController(
      vsync: this,
      duration: BsMotion.normal,
    )..addListener(_onZoomTick);
    _flightLoopPreview = EditorFlightLoopPreview(playback: widget.playback);
  }

  @override
  void dispose() {
    _playbackToggleTimer?.cancel();
    _flightLoopPreview.dispose();
    _zoomController.dispose();
    _canvasZoom.dispose();
    _isPointDragging.dispose();
    super.dispose();
  }

  /// 지금 확대 상태 > 목표 상태로 애니메이션
  void _animateZoomTo(CanvasZoom target) {
    _zoomStart = _canvasZoom.value;
    _zoomTarget = target;
    _zoomController.forward(from: 0);
  }

  void _onZoomTick() {
    _canvasZoom.value = CanvasZoom.lerp(
      _zoomStart,
      _zoomTarget,
      BsMotion.curve.transform(_zoomController.value),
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

  /// 대상 타구가 바뀌면 반복 시작·끝, 멈춘 뒤 같은 타구의 점 끌기·되돌리기는 반복을 다시 켜지 않음 (#388)
  void _onLoopPreviewFlightChanged(BallFlight? previous, BallFlight? flight) {
    if (flight == null) {
      _flightLoopPreview.stop();
      return;
    }
    final bool isSameFlightEdited =
        previous != null && previous.markerTime == flight.markerTime;
    if (isSameFlightEdited && !_flightLoopPreview.isLooping) return;
    _flightLoopPreview.start(flight);
  }

  /// 빈 곳 탭: 두 번 탭 > 2배 확대·원래 크기, 옵션 시트가 열려 있으면 닫기 (선택 해제 대신), 그 외 재생·정지
  /// 선·손잡이를 누른 탭은 여기 오지 않음 (빗나간 뒤 다시 눌러 고르는 경우는 두 번 탭으로 세지 않음)
  bool _tryUseEmptyVideoSpaceTap(
    Offset position,
    Size viewportSize, {
    required bool canTogglePlayback,
  }) {
    final Duration tapTime = _tapClock.elapsed;
    final Duration? lastTapTime = _lastEmptyTapTime;
    if (lastTapTime != null &&
        tapTime - lastTapTime < kDoubleTapTimeout &&
        (position - _lastEmptyTapPosition).distance < kDoubleTapSlop) {
      _lastEmptyTapTime = null;
      _playbackToggleTimer?.cancel();
      _animateZoomTo(_canvasZoom.value.toggledAt(position, viewportSize));
      return true;
    }
    _lastEmptyTapTime = tapTime;
    _lastEmptyTapPosition = position;
    if (!ref.read(editorProvider).isOptionSheetOpen) {
      // 두 번 탭 확대와 겹치지 않게 판정 시간 뒤 재생·정지
      if (canTogglePlayback) {
        _playbackToggleTimer = Timer(
          kDoubleTapTimeout,
          widget.playback.togglePlayback,
        );
      }
      return false;
    }
    // 시트를 닫으면 영상 크기가 바뀌어, 닫는 탭은 두 번 탭의 첫 탭으로 세지 않음
    _lastEmptyTapTime = null;
    ref.read(editorProvider.notifier).closeOptionSheet();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<BallFlight?>(
      editorProvider.select(_toLoopPreviewFlight),
      _onLoopPreviewFlightChanged,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildTopBar(context),
        Expanded(child: _buildVideoArea()),
        const EditorAnalysisIndicator(),
        EditorGuideCard(playback: widget.playback),
        ..._buildBottom(),
      ],
    );
  }

  /// 아래 자리: 평소에는 아래 판, 입력 시트가 가리는 동안에는 가린 높이만큼 비워 영상을 위로
  /// 아래 판은 숨겨 두고 유지 (시트를 연 줄의 상태 보존)
  List<Widget> _buildBottom() {
    final double coveredHeight = ref.watch(editorSheetCoverageProvider);
    return <Widget>[
      SizedBox(height: coveredHeight),
      Offstage(
        offstage: coveredHeight > 0,
        child: EditorBottomPanel(
          playback: widget.playback,
          canSaveDefaultStyle: widget.onDonePressed != null,
        ),
      ),
    ];
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        BsSpacing.screenEdge,
        MediaQuery.paddingOf(context).top + BsSpacing.xs,
        BsSpacing.screenEdge,
        BsSpacing.xs,
      ),
      child: EditorTopBar(
        onClosePressed: widget.onClosePressed,
        onDonePressed: widget.onDonePressed,
        // 저장을 눌렀으면 처음 안내 끝
        onExportPressed: widget.onExportPressed == null
            ? null
            : () {
                ref
                    .read(editorGuideProvider.notifier)
                    .completeStep(EditorGuideStep.save);
                widget.onExportPressed!();
              },
        isSavingShot: widget.isSavingShot,
        testBuildAction: widget.testBuildAction,
      ),
    );
  }

  /// 영상(영역 안에 맞춤) > 잠깐 뜨는 겹침
  Widget _buildVideoArea() {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        EditorVideoCanvas(
          playback: widget.playback,
          video: widget.video,
          videoAspectRatio: widget.videoAspectRatio,
          canvasZoom: _canvasZoom,
          isPointDragging: _isPointDragging,
          onEmptySpaceTapped: _tryUseEmptyVideoSpaceTap,
        ),
        EditorVideoOverlays(
          playback: widget.playback,
          videoAspectRatio: widget.videoAspectRatio,
          canvasZoom: _canvasZoom,
          isPointDragging: _isPointDragging,
          onResetZoomPressed: () => _animateZoomTo(CanvasZoom.identity),
        ),
      ],
    );
  }
}
