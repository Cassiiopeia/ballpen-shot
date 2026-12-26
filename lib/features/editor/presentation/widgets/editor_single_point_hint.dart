import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/editor/application/canvas_view_transform.dart';
import 'package:ballpen_shot/features/editor/application/canvas_zoom.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/presentation/design/components/bs_notice_toast.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 점 1개 안내: 선택한 타구의 점이 1개가 되면 점 위에 "다음 장면에서 빈 곳을 길게 눌러요" 3초
/// 확대·반전 밖(뷰포트 좌표)에 그려 글자가 뒤집히지 않음, 재생 중·선 숨기기 중·점이 1개가 아니면 숨김
/// 큰 글자에서는 영상 폭에 가두지 않고 아래 겹침 자리(isDocked)에 화면 폭으로 그림
class EditorSinglePointHint extends ConsumerStatefulWidget {
  const EditorSinglePointHint({
    super.key,
    required this.canvasZoom,
    required this.position,
    required this.isPlaying,
    this.isDocked = false,
  });

  // 안내를 보여 주는 시간
  static const Duration visibleDuration = Duration(seconds: 3);

  final ValueListenable<CanvasZoom> canvasZoom;
  final ValueListenable<Duration> position;
  final ValueListenable<bool> isPlaying;
  // 영상 아래 겹침 자리의 것인지 (점 위의 것과 둘 중 하나만 그림)
  final bool isDocked;

  @override
  ConsumerState<EditorSinglePointHint> createState() =>
      _EditorSinglePointHintState();
}

class _EditorSinglePointHintState extends ConsumerState<EditorSinglePointHint> {
  // 점 중심에서 안내 알약 아래 끝까지 (선택 고리 반경 + 여백)
  static const double _pointGapPixels = BsSizes.touchTarget / 2 + BsSpacing.xs;

  Timer? _hideTimer;
  bool _isHintShown = false;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  /// 선택 타구·점 수 변화 > 점이 1개가 된 순간에만 3초 표시
  void _onSelectedPointCountChanged((int?, int)? previous, (int?, int) next) {
    final (int? selectedFlightIndex, int pointCount) = next;
    if (selectedFlightIndex == null || pointCount != 1) {
      _hideHint();
      return;
    }
    if (previous == next) return;
    _hideTimer?.cancel();
    setState(() => _isHintShown = true);
    _hideTimer = Timer(EditorSinglePointHint.visibleDuration, _hideHint);
  }

  void _hideHint() {
    _hideTimer?.cancel();
    if (_isHintShown && mounted) setState(() => _isHintShown = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<(int?, int)>(
      editorProvider.select(
        (EditorState state) => (
          state.selectedFlightIndex,
          state.selectedFlight?.points.length ?? 0,
        ),
      ),
      _onSelectedPointCountChanged,
    );
    final (
      BallFlight? flight,
      bool isMirrored,
      bool isTrajectoryVisible,
    ) = ref.watch(
      editorProvider.select(
        (EditorState state) =>
            (state.selectedFlight, state.isMirrored, state.isTrajectoryVisible),
      ),
    );
    // 점 1개 상태면 자리는 유지 (3초 뒤·재생 중에는 투명도로 사라짐)
    final bool hasSinglePoint =
        isTrajectoryVisible &&
        flight != null &&
        flight.points.length == 1 &&
        !ref.watch(impactPickProvider.select((state) => state.isPlacingPoints));
    if (widget.isDocked != BsTypography.isLargeText(context)) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[
          widget.canvasZoom,
          widget.position,
          widget.isPlaying,
        ]),
        builder: (BuildContext context, Widget? child) {
          final bool isVisible =
              hasSinglePoint && _isHintShown && !widget.isPlaying.value;
          if (widget.isDocked) return _buildDockedHint(isVisible);
          return AnimatedOpacity(
            opacity: isVisible ? 1 : 0,
            duration: BsMotion.resolve(context, BsMotion.normal),
            curve: BsMotion.curve,
            child: hasSinglePoint
                ? _buildPositionedHint(flight, isMirrored)
                : const SizedBox.shrink(),
          );
        },
      ),
    );
  }

  // 보일 때만 자리를 차지 (다른 겹침을 밀어 올리지 않음)
  Widget _buildDockedHint(bool isVisible) => AnimatedSwitcher(
    duration: BsMotion.resolve(context, BsMotion.normal),
    child: isVisible
        ? Padding(
            padding: const EdgeInsets.only(
              left: BsSpacing.screenEdge,
              right: BsSpacing.screenEdge,
              bottom: BsSpacing.xs,
            ),
            child: _buildToast(),
          )
        : const SizedBox.shrink(),
  );

  Widget _buildToast() => BsNoticeToast(
    message: KoreanLineBreak.keepWordsWhole(
      AppLocalizations.of(context).editorSinglePointHint,
    ),
    style: BsSurfaceStyle.videoOverlay,
  );

  /// 점 화면 위치 위에 알약 (위 공간이 모자라면 아래, 좌우는 화면 안으로)
  Widget _buildPositionedHint(BallFlight flight, bool isMirrored) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Offset pointPosition =
            CanvasViewTransform(
              viewportSize: constraints.biggest,
              zoom: widget.canvasZoom.value,
              isMirrored: isMirrored,
            ).toViewportPosition(
              flight.pointsInFrameAt(widget.position.value).single.position,
            );
        return CustomSingleChildLayout(
          delegate: _PointHintLayoutDelegate(
            pointPosition: pointPosition,
            pointGapPixels: _pointGapPixels,
          ),
          child: _buildToast(),
        );
      },
    );
  }
}

/// 안내 알약 배치: 점 위 가운데, 위 공간이 모자라면 점 아래, 좌우·위아래는 화면 여백 안
class _PointHintLayoutDelegate extends SingleChildLayoutDelegate {
  const _PointHintLayoutDelegate({
    required this.pointPosition,
    required this.pointGapPixels,
  });

  final Offset pointPosition;
  final double pointGapPixels;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        constraints.biggest,
      ).deflate(const EdgeInsets.symmetric(horizontal: BsSpacing.sm));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final double aboveTop =
        pointPosition.dy - pointGapPixels - childSize.height;
    final double top = aboveTop >= BsSpacing.sm
        ? aboveTop
        : pointPosition.dy + pointGapPixels;
    final double left = clampDouble(
      pointPosition.dx - childSize.width / 2,
      BsSpacing.sm,
      math.max(BsSpacing.sm, size.width - childSize.width - BsSpacing.sm),
    );
    return Offset(
      left,
      clampDouble(
        top,
        BsSpacing.sm,
        math.max(BsSpacing.sm, size.height - childSize.height - BsSpacing.sm),
      ),
    );
  }

  @override
  bool shouldRelayout(_PointHintLayoutDelegate oldDelegate) =>
      oldDelegate.pointPosition != pointPosition ||
      oldDelegate.pointGapPixels != pointGapPixels;
}
