import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/dev_tools/presentation/widgets/dev_tools_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';

/// 개발자 도구 덮개: 화면 좌우 가장자리에 붙는 작은 손잡이(끌어서 높이·쪽 바꿈) > 도구 시트
/// 가장자리에만 두어 영상·영상 위 버튼을 가리지 않음 (#362)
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
  // 처음 높이: 화면 높이 대비
  static const double _initialTopFraction = 0.22;

  double? _buttonTop;
  bool _isOnRightEdge = false;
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

  /// 끌기: 높이는 안전 영역 안, 좌우는 손가락이 있는 쪽 가장자리
  void _moveButton(DragUpdateDetails details, MediaQueryData mediaQuery) {
    setState(() {
      _buttonTop = (_resolveButtonTop(mediaQuery) + details.delta.dy).clamp(
        mediaQuery.padding.top,
        mediaQuery.size.height -
            mediaQuery.padding.bottom -
            BsSizes.touchTarget,
      );
      _isOnRightEdge = details.globalPosition.dx > mediaQuery.size.width / 2;
    });
  }

  /// 옮기기 전 높이는 매번 화면 크기에서 계산 (첫 프레임은 크기가 0일 수 있음)
  double _resolveButtonTop(MediaQueryData mediaQuery) =>
      _buttonTop ?? mediaQuery.size.height * _initialTopFraction;

  @override
  Widget build(BuildContext context) {
    if (!widget.isVisible) return widget.child;
    final MediaQueryData mediaQuery = MediaQuery.of(context);
    final double buttonTop = _resolveButtonTop(mediaQuery);
    return Stack(
      children: <Widget>[
        widget.child,
        if (!_isSheetOpen)
          Positioned(
            left: _isOnRightEdge ? null : 0,
            right: _isOnRightEdge ? 0 : null,
            top: buttonTop,
            child: GestureDetector(
              onPanUpdate: (DragUpdateDetails details) =>
                  _moveButton(details, mediaQuery),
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
    final Alignment edge = _isOnRightEdge
        ? Alignment.centerRight
        : Alignment.centerLeft;
    return BsPressable(
      semanticLabel: DevToolsHost.buttonSemanticLabel,
      isSelected: hasActiveSimulation,
      onPressed: _openSheet,
      child: SizedBox.square(
        dimension: BsSizes.touchTarget,
        child: Align(
          alignment: edge,
          child: BsPanel(
            style: BsSurfaceStyle.videoOverlay,
            radius: BsRadius.sm,
            child: SizedBox(
              width: BsSizes.edgeTabWidth,
              height: BsSizes.touchTarget,
              child: Icon(
                Icons.build_rounded,
                size: BsSizes.iconSmall,
                // 상황 흉내가 켜져 있으면 빨강
                color: hasActiveSimulation
                    ? BsColors.danger
                    : BsColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
