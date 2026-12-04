import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_haptics.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 격자 칸 표식: 손가락 아래 칸을 찾을 때 씀 (칸을 MetaData로 감쌈)
@immutable
class ShotHitTag {
  const ShotHitTag(this.shotId);

  final String shotId;
}

/// 오래 눌러 끌기 선택 영역: 오래 누름(중간 햅틱) > 시작 칸 알림 > 끄는 동안 손가락 아래 칸 알림(고르기 햅틱) > 위·아래 끝에서 자동 스크롤
/// 선택 규칙은 받는 쪽이 정함 (이 위젯은 칸 찾기와 스크롤만)
class ShotDragSelectRegion extends StatefulWidget {
  const ShotDragSelectRegion({
    super.key,
    required this.scrollController,
    required this.onDragStarted,
    required this.onDragMoved,
    required this.onDragEnded,
    required this.child,
    this.bottomOverlayHeight = 0,
  });

  final ScrollController scrollController;
  // 오래 누른 칸의 샷 id
  final ValueChanged<String> onDragStarted;
  // 끄는 중 새로 손가락 아래에 온 칸의 샷 id
  final ValueChanged<String> onDragMoved;
  final VoidCallback onDragEnded;
  // 영역 아래를 덮는 떠 있는 작업 줄 높이 (그 위부터 아래 자동 스크롤 구간)
  final double bottomOverlayHeight;
  final Widget child;

  @override
  State<ShotDragSelectRegion> createState() => _ShotDragSelectRegionState();
}

class _ShotDragSelectRegionState extends State<ShotDragSelectRegion> {
  bool _isDragging = false;
  Offset _dragPosition = Offset.zero;
  String? _lastShotId;
  Timer? _autoScrollTimer;

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    super.dispose();
  }

  void _onLongPressStart(LongPressStartDetails details) {
    final String? shotId = _findShotIdAt(details.localPosition);
    if (shotId == null) return;
    BsHaptics.medium();
    _isDragging = true;
    _dragPosition = details.localPosition;
    _lastShotId = shotId;
    widget.onDragStarted(shotId);
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (!_isDragging) return;
    _dragPosition = details.localPosition;
    _notifyShotUnderPointer();
    _updateAutoScroll();
  }

  void _onLongPressEnd(LongPressEndDetails details) => _finishDrag();

  /// 손을 떼거나 취소됨: 자동 스크롤 멈춤 > 끝 알림
  void _finishDrag() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    if (!_isDragging) return;
    _isDragging = false;
    _lastShotId = null;
    widget.onDragEnded();
  }

  /// 손가락 아래 칸이 바뀌었을 때만 알림 (가벼운 햅틱)
  void _notifyShotUnderPointer() {
    final String? shotId = _findShotIdAt(_dragPosition);
    if (shotId == null || shotId == _lastShotId) return;
    _lastShotId = shotId;
    BsHaptics.selection();
    widget.onDragMoved(shotId);
  }

  /// 위치 > 그 아래 칸의 샷 id (칸 사이 틈·머리글이면 null)
  String? _findShotIdAt(Offset localPosition) {
    final RenderObject? region = context.findRenderObject();
    if (region is! RenderBox) return null;
    final BoxHitTestResult hitTestResult = BoxHitTestResult();
    region.hitTest(hitTestResult, position: localPosition);
    for (final HitTestEntry entry in hitTestResult.path) {
      final HitTestTarget target = entry.target;
      if (target is RenderMetaData && target.metaData is ShotHitTag) {
        return (target.metaData as ShotHitTag).shotId;
      }
    }
    return null;
  }

  /// 끝 구간이면 박자마다 스크롤, 벗어나면 멈춤
  void _updateAutoScroll() {
    if (_readAutoScrollPixelsPerTick() == 0) {
      _autoScrollTimer?.cancel();
      _autoScrollTimer = null;
      return;
    }
    _autoScrollTimer ??= Timer.periodic(
      BsMotion.dragAutoScrollTick,
      (_) => _scrollOneTick(),
    );
  }

  /// 끝에 가까울수록 빠르게: 위 구간은 음수(위로), 아래 구간은 양수(아래로), 그 밖은 0
  double _readAutoScrollPixelsPerTick() {
    final RenderObject? region = context.findRenderObject();
    if (region is! RenderBox) return 0;
    final double bottomEdge = region.size.height - widget.bottomOverlayHeight;
    final double topDepth = BsSizes.dragAutoScrollEdge - _dragPosition.dy;
    final double bottomDepth =
        _dragPosition.dy - (bottomEdge - BsSizes.dragAutoScrollEdge);
    if (topDepth > 0) {
      return -BsSizes.dragAutoScrollMaximumStep *
          (topDepth / BsSizes.dragAutoScrollEdge).clamp(0, 1);
    }
    if (bottomDepth > 0) {
      return BsSizes.dragAutoScrollMaximumStep *
          (bottomDepth / BsSizes.dragAutoScrollEdge).clamp(0, 1);
    }
    return 0;
  }

  /// 한 박자 스크롤 > 새로 손가락 아래에 온 칸 반영 (끝에 닿으면 그대로)
  void _scrollOneTick() {
    final ScrollController controller = widget.scrollController;
    final double pixelsPerTick = _readAutoScrollPixelsPerTick();
    if (!_isDragging || !controller.hasClients || pixelsPerTick == 0) return;
    final ScrollPosition position = controller.position;
    final double targetOffset = (position.pixels + pixelsPerTick).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (targetOffset == position.pixels) return;
    controller.jumpTo(targetOffset);
    _notifyShotUnderPointer();
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(debugOwner: this),
              (LongPressGestureRecognizer recognizer) {
                recognizer
                  ..onLongPressStart = _onLongPressStart
                  ..onLongPressMoveUpdate = _onLongPressMoveUpdate
                  ..onLongPressEnd = _onLongPressEnd
                  ..onLongPressCancel = _finishDrag;
              },
            ),
      },
      child: widget.child,
    );
  }
}
