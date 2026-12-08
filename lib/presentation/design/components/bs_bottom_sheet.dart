import 'package:flutter/material.dart' show showModalBottomSheet;
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';

/// 하단 시트 표시: 화면 폭 시트 + 위 둥근 모서리 + 손잡이, 아래에서 튕기며 자리 잡음, 끌어서·바깥 탭으로 닫힘
/// 화면 코드는 showModalBottomSheet 대신 이것을 씀 (결과: 시트가 pop한 값)
Future<T?> showBsBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  // false: 바깥 탭·끌어내리기로 닫히지 않음 (진행 중 시트)
  bool isDismissible = true,
  // false: 뒤 화면을 어둡게 하지 않음 (입력 결과를 뒤에서 확인하는 시트)
  bool isScrimVisible = true,
  // 시트 면 전체를 감쌈 (열린 뒤 상태에 따라 끌어 닫기를 막는 시트용)
  Widget Function(Widget frame)? wrapFrame,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: isDismissible,
    enableDrag: isDismissible,
    backgroundColor: BsColors.transparent,
    barrierColor: isScrimVisible ? BsColors.scrim : BsColors.transparent,
    elevation: 0,
    sheetAnimationStyle: BsMotion.isReduced(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: BsMotion.sheetEnter,
            reverseDuration: BsMotion.sheetExit,
          ),
    builder: (BuildContext sheetContext) {
      final Widget frame = BsSheetFrame(
        hasHandle: isDismissible,
        child: builder(sheetContext),
      );
      return wrapFrame == null ? frame : wrapFrame(frame);
    },
  );
}

/// 시트 면: 손잡이(끌어 닫을 수 있을 때) > 내용 > 아래 16 + 안전 영역
class BsSheetFrame extends StatelessWidget {
  const BsSheetFrame({super.key, required this.child, this.hasHandle = true});

  final Widget child;
  final bool hasHandle;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BsColors.sheet,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(BsRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildHandle(),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  BsSpacing.screenEdge,
                  0,
                  BsSpacing.screenEdge,
                  BsSpacing.screenEdge,
                ),
                child: _buildSettlingContent(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 손잡이 자리 (손잡이가 없어도 위 여백은 같음)
  Widget _buildHandle() {
    return SizedBox(
      height: BsSpacing.xl + BsSpacing.xs,
      child: Center(
        child: hasHandle
            ? Container(
                width: BsSizes.sheetHandleWidth,
                height: BsSizes.sheetHandleHeight,
                decoration: BoxDecoration(
                  color: BsColors.sheetHandle,
                  borderRadius: BorderRadius.circular(BsRadius.pill),
                ),
              )
            : null,
      ),
    );
  }

  /// 내용만 살짝 넘쳤다 자리 잡음 (면은 바닥에 붙어 있어야 틈이 안 보임)
  Widget _buildSettlingContent(BuildContext context) {
    if (BsMotion.isReduced(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: BsSizes.sheetSettleDistance, end: 0),
      duration: BsMotion.sheetEnter,
      curve: BsMotion.spring,
      child: child,
      builder: (BuildContext context, double offset, Widget? child) =>
          Transform.translate(offset: Offset(0, offset), child: child),
    );
  }
}
