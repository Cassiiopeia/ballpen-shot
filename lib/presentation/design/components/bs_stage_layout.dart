import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/phrase_line_break.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import '../tokens/bs_typography.dart';
import 'bs_rise_in.dart';

/// 무대 화면 틀: 검정 무대 > 장면(남는 높이) > 얇고 큰 제목·설명 > 아래 버튼
/// 새 버전 안내에서 뽑은 공통 기준. 장면은 사실적인 공·빛처럼 화면마다 움직임 하나
class BsStageLayout extends StatelessWidget {
  const BsStageLayout({
    super.key,
    required this.scene,
    required this.title,
    this.body,
    required this.actions,
    this.isSingleLineTitle = false,
  });

  final Widget scene;
  final String title;
  // true: 제목을 한 줄로 두고 넘치면 줄임 (이름처럼 꺾이면 안 되는 제목)
  final bool isSingleLineTitle;
  // 제목 아래 설명 (null: 없음)
  final String? body;
  // 아래 버튼 칸 (주 버튼은 BsPillButton isPrimary + isExpanded, 그 아래 글자만 버튼)
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: BsColors.renderStage,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) => Column(
            children: <Widget>[
              Expanded(child: scene),
              // 글자를 아주 크게 키우면 장면은 최소 높이를 지키고 글·버튼 칸이 스크롤
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      constraints.maxHeight - BsSizes.stageMinimumSceneHeight,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      _buildMessage(),
                      BsRiseIn(
                        delay: BsMotion.stageStep * 2,
                        child: Padding(
                          padding: const EdgeInsets.all(BsSpacing.screenEdge),
                          child: actions,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessage() {
    final String? body = this.body;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        BsSpacing.sheetEdge,
        BsSpacing.xl,
        BsSpacing.sheetEdge,
        BsSpacing.sm,
      ),
      child: Column(
        children: <Widget>[
          BsRiseIn(child: _buildTitle()),
          if (body != null) ...<Widget>[
            const SizedBox(height: BsSpacing.sm),
            BsRiseIn(
              delay: BsMotion.stageStep,
              child: Text(
                body,
                textAlign: TextAlign.center,
                style: BsTypography.stageBody,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTitle() {
    final Widget text = Text(
      isSingleLineTitle ? title : PhraseLineBreak.apply(title),
      semanticsLabel: title,
      maxLines: isSingleLineTitle ? 1 : null,
      textAlign: TextAlign.center,
      style: BsTypography.stageTitle,
    );
    return isSingleLineTitle
        ? FittedBox(fit: BoxFit.scaleDown, child: text)
        : text;
  }
}
