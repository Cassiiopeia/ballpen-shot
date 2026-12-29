import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/editor/presentation/stage/export_stage_layout.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 저장 화면의 뼈대: 장면 + 아래 글·버튼. 버튼은 늘 화면 아래 같은 자리, 글·버튼은 상태가 바뀌면 교차
class ExportStageFrame extends StatelessWidget {
  const ExportStageFrame({
    super.key,
    required this.scene,
    required this.words,
    required this.buttons,
    required this.phaseKey,
  });

  final Widget scene;
  final Widget words;
  final Widget buttons;
  // 바뀌면 글·버튼을 교차 (진행률만 바뀔 때는 그대로)
  final Object phaseKey;

  // 아래 그늘이 덮는 화면 높이 비율 (큰 글자는 글이 높이 올라와 더 위부터)
  static const double _shadeHeightFactor = 0.64;
  static const double _largeTextShadeHeightFactor = 0.76;
  // 교차 앞 절반에 옛 글이 사라지고 뒤 절반에 새 글이 나옴 (겹쳐 보이지 않게, 나가는 쪽은 거꾸로 재생)
  static const Curve _phaseSwitchCurve = Interval(
    0.5,
    1,
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final Widget panel = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(BsSpacing.screenEdge),
        child: AnimatedSwitcher(
          duration: BsMotion.resolve(context, BsMotion.exportReveal),
          switchInCurve: _phaseSwitchCurve,
          switchOutCurve: _phaseSwitchCurve,
          layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
            alignment: Alignment.bottomCenter,
            children: <Widget>[...previous, ?current],
          ),
          child: Column(
            key: ValueKey<Object>(phaseKey),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              words,
              const SizedBox(height: BsSpacing.xl),
              buttons,
            ],
          ),
        ),
      ),
    );
    if (exportStageLayout == ExportStageLayout.card) {
      return Column(
        children: <Widget>[
          Expanded(
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(BsSpacing.screenEdge),
                child: scene,
              ),
            ),
          ),
          panel,
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        scene,
        Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            heightFactor: BsTypography.isLargeText(context)
                ? _largeTextShadeHeightFactor
                : _shadeHeightFactor,
            widthFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    BsColors.background.withValues(alpha: 0),
                    BsColors.background.withValues(alpha: 0.85),
                    BsColors.background.withValues(alpha: 0.95),
                  ],
                  stops: const <double>[0, 0.48, 1],
                ),
              ),
            ),
          ),
        ),
        Align(alignment: Alignment.bottomCenter, child: panel),
      ],
    );
  }
}
