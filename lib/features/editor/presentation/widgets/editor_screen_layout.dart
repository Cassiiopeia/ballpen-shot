import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_playback.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_auto_track_layer.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_default_style_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_export_button.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_option_band.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_playback_bar.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_tool_rail.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_top_bar.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_video_canvas.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 편집 화면 배치: 영상 영역(위 줄·도구 줄·자동 감지 알약 겹침) > 재생 줄 > 옵션 띠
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

  @override
  State<EditorScreenLayout> createState() => _EditorScreenLayoutState();
}

class _EditorScreenLayoutState extends State<EditorScreenLayout>
    with SingleTickerProviderStateMixin {
  // 위 줄 아래에서 도구 줄이 시작하는 높이
  static const double _toolRailTopInset =
      BsSizes.iconButton + BsSpacing.sm + BsSpacing.sm;
  // 자동 감지 알약·후보 패널이 도구 줄과 겹치지 않게 비우는 오른쪽 폭
  static const double _toolRailReservedWidth =
      BsSpacing.screenEdge + BsSizes.toolButton + BsSpacing.sm;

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
          Expanded(child: _buildVideoStage()),
          EditorPlaybackBar(playback: widget.playback),
          const EditorOptionBand(),
        ],
      ),
    );
  }

  /// 영상 위 겹침: 영상 > 상단 바, 기본 스타일 버튼, 영상 저장 버튼, 자동 분석 알림, 도구 줄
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
          child: EditorTopBar(
            onClosePressed: widget.onClosePressed,
            canvasZoom: _canvasZoom,
            onResetZoomPressed: _onResetZoomPressed,
            onDonePressed: widget.onDonePressed,
            isSavingShot: widget.isSavingShot,
          ),
        ),
        if (widget.onDonePressed != null)
          const Positioned(
            top: _toolRailTopInset,
            left: BsSpacing.screenEdge,
            right: BsSpacing.screenEdge,
            child: Center(child: EditorDefaultStyleButton()),
          ),
        if (widget.onExportPressed != null)
          Positioned(
            top: _toolRailTopInset,
            left: BsSpacing.screenEdge,
            child: EditorExportButton(onPressed: widget.onExportPressed!),
          ),
        Positioned(
          left: BsSpacing.screenEdge,
          right: _toolRailReservedWidth,
          bottom: BsSpacing.md,
          child: Center(child: EditorAutoTrackLayer(playback: widget.playback)),
        ),
        const Positioned(
          top: _toolRailTopInset,
          right: BsSpacing.screenEdge,
          bottom: BsSpacing.sm,
          // 낮은 화면에서는 도구 줄 전체를 줄여 한눈에 유지
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: EditorToolRail(),
          ),
        ),
      ],
    );
  }
}
