import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/home/presentation/widgets/home_ball_scene.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_library_retry.dart';
import 'package:ballpen_shot/presentation/design/components/bs_stage_layout.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 시작 화면: 공 장면 + 이름·한 줄 소개 + 주 버튼, 위에 남은 분석·설정·분석 카드 (샷이 없을 때, 웹)
class HomeStartView extends StatelessWidget {
  const HomeStartView({
    super.key,
    required this.analysisCard,
    required this.pickVideoAction,
    this.topTrailing = const SizedBox.shrink(),
    this.topLeading = const SizedBox.shrink(),
  });

  // 설정 버튼 아래 분석 카드 (볼 것이 없으면 높이 0)
  final Widget analysisCard;
  final Widget pickVideoAction;
  // 왼쪽 위 모서리 (남은 분석 표시)
  final Widget topLeading;
  // 오른쪽 위 모서리 (설정 진입 버튼 등)
  final Widget topTrailing;

  static const double _maximumContentWidth = 420;
  // 분석 카드가 장면 자리에서 차지할 수 있는 최대 비율
  static const double _maximumCardFraction = 0.6;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return Stack(
      children: <Widget>[
        BsStageLayout(
          scene: _buildScene(),
          title: texts.appName,
          isSingleLineTitle: true,
          body: texts.homeIntroduction,
          actions: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maximumContentWidth),
            child: HomeLibraryRetry(child: pickVideoAction),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              BsSpacing.screenEdge,
              BsSpacing.sm,
              BsSpacing.screenEdge,
              0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[topLeading, topTrailing],
            ),
          ),
        ),
      ],
    );
  }

  /// 머리 버튼 자리 > 분석 카드(길면 안에서 스크롤) > 남는 높이에 공 장면
  Widget _buildScene() {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) => Column(
        children: <Widget>[
          const SizedBox(height: BsSizes.touchTarget + BsSpacing.sm),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: _maximumContentWidth,
              maxHeight: constraints.maxHeight * _maximumCardFraction,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: BsSpacing.screenEdge,
              ),
              child: analysisCard,
            ),
          ),
          const Expanded(child: HomeBallScene()),
        ],
      ),
    );
  }
}
