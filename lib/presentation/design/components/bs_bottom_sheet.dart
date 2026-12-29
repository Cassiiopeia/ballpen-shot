import 'package:flutter/material.dart' show showModalBottomSheet;
import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_radius.dart';
import '../tokens/bs_spacing.dart';

/// 하단 시트 표시: 화면 폭 시트 + 위 둥근 모서리 + 손잡이, 아래에서 감속하며 올라옴, 끌어서·바깥 탭으로 닫힘
/// 화면 코드는 showModalBottomSheet 대신 이것을 씀 (결과: 시트가 pop한 값)
Future<T?> showBsBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  // false: 바깥 탭·끌어내리기로 닫히지 않음 (진행 중 시트)
  bool isDismissible = true,
  // false: 뒤 화면을 어둡게 하지 않음 (입력 결과를 뒤에서 확인하는 시트)
  bool isScrimVisible = true,
  // true: 내용이 시트 가장자리·맨 위까지 채움 (손잡이는 내용 위에 겹침)
  bool isFullBleed = false,
  // isFullBleed 시트의 면 색 (null: 앱 바탕)
  Color? fullBleedColor,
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
        isFullBleed: isFullBleed,
        fullBleedColor: fullBleedColor,
        child: builder(sheetContext),
      );
      return wrapFrame == null ? frame : wrapFrame(frame);
    },
  );
}

/// 시트 면: 손잡이(끌어 닫을 수 있을 때) > 내용 > 아래 16 + 안전 영역 (isFullBleed: 여백 없이, 손잡이는 겹침)
class BsSheetFrame extends StatelessWidget {
  const BsSheetFrame({
    super.key,
    required this.child,
    this.hasHandle = true,
    this.isFullBleed = false,
    this.fullBleedColor,
  });

  final Widget child;
  final bool hasHandle;
  final bool isFullBleed;
  final Color? fullBleedColor;

  @override
  Widget build(BuildContext context) {
    const BorderRadius corners = BorderRadius.vertical(
      top: Radius.circular(BsRadius.sheet),
    );
    if (isFullBleed) {
      return ClipRRect(
        borderRadius: corners,
        child: ColoredBox(
          color: fullBleedColor ?? BsColors.background,
          child: SafeArea(
            top: false,
            child: Stack(
              children: <Widget>[
                child,
                Positioned(top: 0, left: 0, right: 0, child: _buildHandle()),
              ],
            ),
          ),
        ),
      );
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BsColors.sheet,
        borderRadius: corners,
        border: Border(top: BorderSide(color: BsColors.lineStrong)),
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
                  BsSpacing.sheetEdge,
                  0,
                  BsSpacing.sheetEdge,
                  BsSpacing.screenEdge,
                ),
                child: child,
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
}
