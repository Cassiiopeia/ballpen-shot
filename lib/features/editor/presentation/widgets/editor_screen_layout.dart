import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_analysis_indicator.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_dock.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_notice_toast.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_status_badge.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_timeline_bar.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_top_bar.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 편집 화면 배치: 위 줄 > 영상 영역(왼쪽 위 분석 표시·상태 알림·자동 감지 알약 겹침) > 타임라인 띠(모든 탭 공통) > 아래 도크(옵션 패널 + 탭 줄)
/// 영상 확대 상태 소유 (화면 표시용, 위 줄의 원래 크기 버튼과 공유)
class EditorScreenLayout extends StatefulWidget {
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
  State<EditorScreenLayout> createState() => _EditorScreenLayoutState();
}

class _EditorScreenLayoutState extends State<EditorScreenLayout>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<CanvasZoom> _canvasZoom = ValueNotifier<CanvasZoom>(
    CanvasZoom.identity,
  );
  late final AnimationController _zoomResetController;
  CanvasZoom _zoomResetStart = CanvasZoom.identity;

  @override
  void initState() {
    super.initState();
    _zoomResetController = AnimationController(
      vsync: this,
      duration: BsMotion.normal,
    )..addListener(_onZoomResetTick);
  }

  @override
  void dispose() {
    _zoomResetController.dispose();
    _canvasZoom.dispose();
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BsSpacing.screenEdge,
              vertical: BsSpacing.sm,
            ),
            child: EditorTopBar(
              onClosePressed: widget.onClosePressed,
              canvasZoom: _canvasZoom,
              onResetZoomPressed: _onResetZoomPressed,
              onDonePressed: widget.onDonePressed,
              isSavingShot: widget.isSavingShot,
              testBuildAction: widget.testBuildAction,
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: BsSpacing.sm),
              child: _buildVideoStage(),
            ),
          ),
          EditorTimelineBar(playback: widget.playback),
          EditorDock(
            playback: widget.playback,
            canSaveDefaultStyle: widget.onDonePressed != null,
            onExportPressed: widget.onExportPressed,
          ),
        ],
      ),
    );
  }

  /// 영상 위 겹침: 영상 > 상태 알림(가운데)·분석 표시(왼쪽 위, 펼치면 아래로), 아래쪽 알림(지움 되돌리기·안내) + 자동 분석 결과 알림
  Widget _buildVideoStage() {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: EditorVideoCanvas(
            playback: widget.playback,
            video: widget.video,
            videoAspectRatio: widget.videoAspectRatio,
            canvasZoom: _canvasZoom,
          ),
        ),
        Positioned(
          top: BsSpacing.sm,
          left: BsSpacing.screenEdge,
          right: BsSpacing.screenEdge,
          child: Stack(
            children: <Widget>[
              Align(
                alignment: Alignment.topCenter,
                child: EditorStatusBadge(playback: widget.playback),
              ),
              const Align(
                alignment: Alignment.topLeft,
                child: EditorAnalysisIndicator(),
              ),
            ],
          ),
        ),
        Positioned(
          left: BsSpacing.screenEdge,
          right: BsSpacing.screenEdge,
          bottom: BsSpacing.screenEdge,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const EditorNoticeToast(),
              EditorAutoTrackLayer(playback: widget.playback),
            ],
          ),
        ),
      ],
    );
  }
}
