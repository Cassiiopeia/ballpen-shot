import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 저장 시트 공통 조각 (한 건·여러 건): 장면 아래 큰 진행률
class ExportProgressText extends StatelessWidget {
  const ExportProgressText(this.progress, {super.key});

  final double progress;

  @override
  Widget build(BuildContext context) => Text(
    PercentLabelFormatter.formatProgress(progress),
    textAlign: TextAlign.center,
    style: BsTypography.display,
  );
}

/// 저장 시트의 보조 문구 한 줄
class ExportMessageText extends StatelessWidget {
  const ExportMessageText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Text(
    KoreanLineBreak.keepWordsWhole(message),
    semanticsLabel: message,
    textAlign: TextAlign.center,
    style: BsTypography.body.copyWith(color: BsColors.textSecondary),
  );
}

/// 만드는 중 본문 높이를 바닥으로 깔고 지금 본문을 아래에 붙임 (완료로 바뀌어도 장면 자리가 그대로)
class ExportSteadyBody extends StatelessWidget {
  const ExportSteadyBody({
    super.key,
    required this.heightReference,
    required this.children,
  });

  final List<Widget> heightReference;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.bottomCenter,
    children: <Widget>[
      Visibility(
        visible: false,
        maintainSize: true,
        maintainAnimation: true,
        maintainState: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: heightReference,
        ),
      ),
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ],
  );
}
