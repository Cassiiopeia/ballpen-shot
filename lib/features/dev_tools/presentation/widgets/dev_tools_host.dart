import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_icon_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 개발자 도구 덮개: 끌어서 옮기는 플로팅 버튼 > 도구 시트
/// MaterialApp.builder 에서 한 번만 감쌈, 보이지 않는 조건이면 child 그대로 (isVisible 기본값은 빌드 판정)
class DevToolsHost extends ConsumerStatefulWidget {
  const DevToolsHost({
    super.key,
    required this.navigatorKey,
    required this.child,
    this.isVisible = AppBuildFlavor.shouldShowDevTools,
  });

  // 앱 최상위 Navigator (시트와 편집 화면을 올림, 이 위젯은 Navigator 위에 있음)
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final bool isVisible;

  static const String buttonSemanticLabel = '개발자 도구';

  @override
  ConsumerState<DevToolsHost> createState() => _DevToolsHostState();
}

class _DevToolsHostState extends ConsumerState<DevToolsHost> {
  // 처음 위치: 왼쪽, 편집 화면 조작을 가리지 않는 위쪽 영상 영역 아래 (화면 높이 대비)
  static const double _initialTopFraction = 0.22;
  // 켜진 흉내 표시 점 크기
  static const double _activeDotSize = BsSpacing.sm;

  Offset? _buttonOffset;
  bool _isSheetOpen = false;

  Future<void> _openSheet() async {
    final BuildContext? navigatorContext = widget.navigatorKey.currentContext;
    if (navigatorContext == null || _isSheetOpen) return;
    setState(() => _isSheetOpen = true);
    await showBsBottomSheet<void>(
      context: navigatorContext,
      builder: (BuildContext sheetContext) =>
          DevToolsSheet(navigatorKey: widget.navigatorKey),
    );
    if (mounted) setState(() => _isSheetOpen = false);
  }

  /// 끌기: 안전 영역 안쪽 화면 안으로만
  void _moveButton(Offset delta, Size screenSize, EdgeInsets safePadding) {
    final Offset current = _buttonOffset ?? Offset.zero;
    setState(() {
      _buttonOffset = Offset(
        (current.dx + delta.dx).clamp(
          safePadding.left,
          screenSize.width - safePadding.right - BsSizes.touchTarget,
        ),
        (current.dy + delta.dy).clamp(
          safePadding.top,
          screenSize.height - safePadding.bottom - BsSizes.touchTarget,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isVisible) return widget.child;
    final MediaQueryData mediaQuery = MediaQuery.of(context);
    final Offset buttonOffset = _buttonOffset ??= Offset(
      mediaQuery.padding.left + BsSpacing.screenEdge,
      mediaQuery.size.height * _initialTopFraction,
    );
    return Stack(
      children: <Widget>[
        widget.child,
        if (!_isSheetOpen)
          Positioned(
            left: buttonOffset.dx,
            top: buttonOffset.dy,
            child: GestureDetector(
              onPanUpdate: (DragUpdateDetails details) => _moveButton(
                details.delta,
                mediaQuery.size,
                mediaQuery.padding,
              ),
              child: _buildButton(),
            ),
          ),
      ],
    );
  }

  Widget _buildButton() {
    final bool hasActiveSimulation = ref.watch(
      devSimulationProvider.select(
        (DevSimulation simulation) => simulation.hasActiveSimulation,
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        BsIconButton(
          icon: Icons.build_rounded,
          semanticLabel: DevToolsHost.buttonSemanticLabel,
          isSelected: hasActiveSimulation,
          onPressed: _openSheet,
        ),
        if (hasActiveSimulation)
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: _activeDotSize,
              height: _activeDotSize,
              decoration: const BoxDecoration(
                color: BsColors.danger,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    );
  }
}
